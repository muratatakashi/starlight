import Domain
import Foundation
import Observation
import os

/// `GitRepoRepository` の実装。GitHub から届いた値（`_records`）と、保存先から読んだスター状態（`_loadedStarStates`）、
/// 自分の操作（`_starOverrides`）を合成して `gitRepos` を作る。画面はこの 1 か所だけを参照する（Single Source of Truth。ADR 0002）
///
/// スターの保存先（端末か GitHub か）は `StarStore` の後ろに隠れていて、ここでは区別しない（ADR 0004）
@Observable
final class LiveGitRepoRepository: GitRepoRepository {
    /// 画面に出すリポジトリ。`_records` か `_starOverrides` が変わったときだけ作り直す
    private(set) var gitRepos: [GitRepo] = []

    @ObservationIgnored private let _remote: any SearchRemoteDataSource
    @ObservationIgnored private let _cache: SearchResponseCache
    @ObservationIgnored private let _starStore: any StarStore
    /// ログインの状態を見張る相手。Repository より長く生きるので、弱く持つ
    @ObservationIgnored private weak var _authRepository: (any AuthRepository)?
    @ObservationIgnored private let _logger = Logger(subsystem: "StarlightKit", category: "LiveGitRepoRepository")

    /// GitHub から届いた値。応答の順のまま
    @ObservationIgnored private var _records: [GitRepoRecord] = []
    /// 保存先から読んだスター状態。読み終わるまでは空（スターなしとして出す。ADR 0006）
    @ObservationIgnored private var _loadedStarStates: [GitRepoID: Bool] = [:]
    /// 自分の操作によるスター状態。差分ではなく「今の状態」で持つので、何度検索し直しても数がずれない。
    /// 読み直しが終わったら、保存中でないものは捨てて保存先の状態を正とする
    @ObservationIgnored private var _starOverrides: [GitRepoID: Bool] = [:]
    /// 保存中のリポジトリ。読み直しが終わっても、これらの操作は捨てない
    @ObservationIgnored private var _savingIDs: Set<GitRepoID> = []
    /// 読み込みの世代。消去や新しい読み込みで進め、古い読み込みの結果を使わないようにする
    @ObservationIgnored private var _starStatesGeneration = 0
    /// 読み込み中のスター状態。テストで終わるのを待つために公開している
    @ObservationIgnored private(set) var pendingStarStates: Task<Void, Never>?
    /// `gitRepos` の id から位置を引く索引
    @ObservationIgnored private var _indexByID: [GitRepoID: Int] = [:]
    /// 今出している一覧を作った検索の条件。再取得はこの条件で検索し直す
    @ObservationIgnored private var _lastQuery: SearchQuery?

    /// `authRepository` を渡すと、ログアウトの状態になるたびにスター状態を消す。
    /// 手動のログアウトだけでなく、トークンの更新を拒否されたときなどの自動のログアウトも拾うため
    init(
        remote: any SearchRemoteDataSource,
        cache: SearchResponseCache,
        starStore: any StarStore,
        authRepository: (any AuthRepository)? = nil
    ) {
        self._remote = remote
        self._cache = cache
        self._starStore = starStore
        self._authRepository = authRepository
        self._observeSignOut()
    }

    /// `_authRepository.state` の変化を見張り、`.signedOut` になったらスター状態を消す。
    /// `withObservationTracking` は 1 回の変化で終わるので、変化のたびに見張り直す。
    /// 変化の通知は値が変わる前に届くので、変わったあとの値は次の MainActor の実行で読む
    private func _observeSignOut() {
        guard let authRepository = self._authRepository else {
            return
        }
        withObservationTracking {
            _ = authRepository.state
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                if self._authRepository?.state == .signedOut {
                    self.clearStarStates()
                }
                self._observeSignOut()
            }
        }
    }

    func gitRepo(id: GitRepoID) -> GitRepo? {
        self._indexByID[id].map { self.gitRepos[$0] }
    }

    func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome {
        do {
            let data = try await self._remote.search(query)
            let records = try GitRepoDecoder.decode(data)
            self._replaceRecords(records, query: query)
            if query.isDefault {
                self._saveCache(data)
            }
            return .fresh
        } catch {
            // 一覧を出したあとの失敗：今の一覧を残したまま失敗を伝える
            guard self._records.isEmpty else {
                throw error
            }
            // 何も出ていないときの既定の検索の失敗：キャッシュがあれば出す。
            // 打ち込んだ検索語の結果として既定の検索の結果を出さないよう、ほかの検索では使わない
            guard
                query.isDefault,
                let cached = self._cache.load(),
                let records = try? GitRepoDecoder.decode(cached),
                !records.isEmpty
            else {
                throw error
            }
            self._replaceRecords(records, query: .default)
            return .cached(reason: error)
        }
    }

    func refresh() async throws(AppError) -> SearchOutcome {
        try await self.search(self._lastQuery ?? .default)
    }

    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
        guard let gitRepo = self.gitRepo(id: id) else {
            throw .notFound
        }
        let previous = self._starOverrides[id]

        // 先に画面へ反映し（楽観的更新）、保存に失敗したら元に戻す
        self._starOverrides[id] = isStarred
        self._savingIDs.insert(id)
        self._recompose()
        defer {
            self._savingIDs.remove(id)
        }
        do {
            try await self._starStore.save(isStarred: isStarred, id: id, fullName: gitRepo.fullName)
        } catch {
            self._starOverrides[id] = previous
            self._recompose()
            // 401 ならログインを促すなど、理由ごとに表示を変えられるよう、そのまま伝える
            throw error
        }
    }

    func reloadStarStates() {
        self._starStatesGeneration += 1
        let generation = self._starStatesGeneration
        let targets = Dictionary(
            self._records.map { ($0.id, $0.fullName) },
            uniquingKeysWith: { first, _ in first }
        )
        self.pendingStarStates?.cancel()
        self.pendingStarStates = Task { [weak self] in
            guard let self else {
                return
            }
            let states = await self._starStore.loadStates(for: targets)
            // 読んでいる間に消された、または新しい読み込みが始まったら、この結果は使わない
            guard generation == self._starStatesGeneration else {
                return
            }
            self._loadedStarStates = states
            self._starOverrides = self._starOverrides.filter { self._savingIDs.contains($0.key) }
            self._recompose()
        }
    }

    func clearStarStates() {
        self._starStatesGeneration += 1
        self.pendingStarStates?.cancel()
        self._loadedStarStates = [:]
        self._starOverrides = [:]
        self._recompose()
    }

    private func _replaceRecords(_ records: [GitRepoRecord], query: SearchQuery) {
        self._records = records
        self._lastQuery = query
        self._recompose()
        // 一覧は先に出し、スター状態は読み終わってから反映する（ADR 0006）
        self.reloadStarStates()
    }

    private func _saveCache(_ data: Data) {
        do {
            try self._cache.save(data)
        } catch {
            // キャッシュは次回のオフライン表示のためのもの。保存できなくても今回の検索は成功として扱う
            self._logger.error("検索の応答をキャッシュに保存できませんでした")
        }
    }

    private func _recompose() {
        let isCountedInStarCount = self._starStore.isCountedInStarCount
        let gitRepos = self._records.map { record in
            let loaded = self._loadedStarStates[record.id] ?? false
            // GitHub から読んだ状態はスター数に含まれている。端末に保存した状態は含まれていない（ADR 0006）
            return record.makeGitRepo(
                serverIsStarred: isCountedInStarCount && loaded,
                isStarred: self._starOverrides[record.id] ?? loaded
            )
        }
        self._indexByID = Dictionary(
            gitRepos.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        self.gitRepos = gitRepos
    }
}

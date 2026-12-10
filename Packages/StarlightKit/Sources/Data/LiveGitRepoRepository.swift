import Domain
import Foundation
import Observation
import os

/// `GitRepoRepository` の実装。GitHub から届いた値（`_records`）と自分のスター状態（`_starOverrides`）を合成して
/// `gitRepos` を作る。画面はこの 1 か所だけを参照する（Single Source of Truth。ADR 0002）
@Observable
final class LiveGitRepoRepository: GitRepoRepository {
    /// 画面に出すリポジトリ。`_records` か `_starOverrides` が変わったときだけ作り直す
    private(set) var gitRepos: [GitRepo] = []

    @ObservationIgnored private let _remote: any SearchRemoteDataSource
    @ObservationIgnored private let _cache: SearchResponseCache
    @ObservationIgnored private let _starStore: any StarStore
    @ObservationIgnored private let _logger = Logger(subsystem: "StarlightKit", category: "LiveGitRepoRepository")

    /// GitHub から届いた値。応答の順のまま
    @ObservationIgnored private var _records: [GitRepoRecord] = []
    /// 自分のスター状態。差分ではなく「今の状態」で持つので、何度検索し直しても数がずれない
    @ObservationIgnored private var _starOverrides: [GitRepoID: Bool] = [:]
    /// `gitRepos` の id から位置を引く索引
    @ObservationIgnored private var _indexByID: [GitRepoID: Int] = [:]
    /// 今出している一覧を作った検索の条件。再取得はこの条件で検索し直す
    @ObservationIgnored private var _lastQuery: SearchQuery?

    init(remote: any SearchRemoteDataSource, cache: SearchResponseCache, starStore: any StarStore) {
        self._remote = remote
        self._cache = cache
        self._starStore = starStore
        do {
            self._starOverrides = try starStore.loadAll()
        } catch {
            // 読めなくても一覧は表示できるので、保存済みのスターなしで続ける
            self._logger.error("保存済みのスターを読み込めませんでした")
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
        guard self.gitRepo(id: id) != nil else {
            throw .notFound
        }
        let previous = self._starOverrides[id]

        // 先に画面へ反映し（楽観的更新）、保存に失敗したら元に戻す
        self._starOverrides[id] = isStarred
        self._recompose()
        do {
            try self._starStore.save(isStarred: isStarred, for: id)
        } catch {
            self._starOverrides[id] = previous
            self._recompose()
            throw .persistence
        }
    }

    private func _replaceRecords(_ records: [GitRepoRecord], query: SearchQuery) {
        self._records = records
        self._lastQuery = query
        self._recompose()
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
        let gitRepos = self._records.map { record in
            // 段階 1：検索の API からは自分がスター済みかが分からないので、GitHub 上のスター状態は false として扱い、
            // 端末に保存したスター状態だけを反映する（ADR 0004）
            record.makeGitRepo(serverIsStarred: false, isStarred: self._starOverrides[record.id] ?? false)
        }
        self._indexByID = Dictionary(
            gitRepos.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        self.gitRepos = gitRepos
    }
}

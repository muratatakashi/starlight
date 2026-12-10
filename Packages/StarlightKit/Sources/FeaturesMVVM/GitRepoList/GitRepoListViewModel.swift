import Domain
import Foundation
import Observation

/// リポジトリ一覧の状態を持つ ViewModel
///
/// リポジトリの一覧は Repository が持つ（Single Source of Truth）。ここでは読み込みの状態、バナー、検索語だけを持つ
@Observable
final class GitRepoListViewModel {
    enum Phase: Equatable {
        /// 初回の読み込み中（スケルトンを出す）
        case loading
        /// 一覧を表示している（0 件のときも含む）
        case loaded
        /// 取得もキャッシュもできず、出すものがない（全画面のエラーを出す）
        case failed(AppError)
    }

    /// 入力が止まってから検索するまでの時間（ADR 0008）
    static let searchDelay: Duration = .milliseconds(500)

    private(set) var phase: Phase = .loading
    /// 最新の結果を出せていない理由。nil でなければ、一覧の上にバナーを出す
    private(set) var bannerError: AppError?

    /// 検索バーの入力。変わるたびに、少し待ってから検索する
    var searchText = "" {
        didSet {
            if oldValue != self.searchText {
                self._scheduleSearch()
            }
        }
    }

    /// 待っている、または通信中の検索バーからの検索。テストで終わるのを待つために公開している
    @ObservationIgnored private(set) var pendingSearch: Task<Void, Never>?

    @ObservationIgnored private let _repository: any GitRepoRepository
    @ObservationIgnored private let _sleeper: any Sleeper
    /// 最後に検索できた条件。同じ条件で検索し直さないために使う
    @ObservationIgnored private var _lastQuery: SearchQuery?

    init(repository: any GitRepoRepository, sleeper: any Sleeper = TaskSleeper()) {
        self._repository = repository
        self._sleeper = sleeper
    }

    var isShowingBanner: Bool {
        self.bannerError != nil
    }

    /// Repository の値をそのまま返す（コピーしない）
    var gitRepos: [GitRepo] {
        self._repository.gitRepos
    }

    /// 初回の読み込みと、エラー画面からのリトライ。表示済みなら何もしない
    ///
    /// iPhone では詳細から戻るたびに一覧の `.task` が呼ばれるので、取得し直さないようにしている
    func load() async {
        if self.phase == .loaded {
            return
        }
        self.phase = .loading
        await self._search(Self._query(for: self.searchText))
    }

    /// プル更新と、バナーからのリトライ。検索バーの検索語で検索し直す。取得中も今の一覧を出したままにする
    func refresh() async {
        let pending = self.pendingSearch
        pending?.cancel()
        await pending?.value
        await self._search(Self._query(for: self.searchText))
    }

    /// 前の検索を取り消し、少し待ってから検索する
    ///
    /// 前の検索が終わるのを待ってから次の検索を始めるので、古い結果が新しい結果を上書きすることはない
    private func _scheduleSearch() {
        let previous = self.pendingSearch
        previous?.cancel()
        let query = Self._query(for: self.searchText)
        self.pendingSearch = Task { [weak self, sleeper = self._sleeper] in
            await previous?.value
            do {
                try await sleeper.sleep(for: Self.searchDelay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, query != self._lastQuery else {
                return
            }
            await self._search(query)
        }
    }

    private func _search(_ query: SearchQuery) async {
        if case .failed = self.phase {
            self.phase = .loading
        }
        do {
            let outcome = try await self._repository.search(query)
            self._lastQuery = query
            self.phase = .loaded
            switch outcome {
            case .fresh:
                self.bannerError = nil
            case .cached(let reason):
                self.bannerError = reason
            }
        } catch {
            // 次の入力で取り消された検索のエラーは、ユーザーに見せない
            if Task.isCancelled {
                return
            }
            if self._repository.gitRepos.isEmpty {
                self.phase = .failed(error)
            } else {
                // 今のデータを残して、バナーで失敗を伝える
                self.bannerError = error
            }
        }
    }

    /// 検索バーの入力を検索の条件にする。空（空白だけを含む）なら既定の検索、そうでなければ一致度の高い順
    private static func _query(for text: String) -> SearchQuery {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .default
        }
        return SearchQuery(text: trimmed, sort: .bestMatch)
    }
}

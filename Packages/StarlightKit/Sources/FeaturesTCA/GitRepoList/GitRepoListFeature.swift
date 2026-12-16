import ComposableArchitecture
import Domain
import Foundation

/// リポジトリ一覧の Reducer（設計書 §12.2）
///
/// 持ち主は `GitRepoRepository`。ここでは `GitRepoClient.gitRepos` を購読して、届いた値を `State` に写すだけにする。
/// 検索の結果も、Repository が変わったことで購読から戻ってくる（ADR 0013）
@Reducer
nonisolated public struct GitRepoListFeature {
    /// 一覧の読み込みの段階
    public enum Phase: Equatable {
        /// 初回の読み込み中（スケルトンを出す）
        case loading
        /// 一覧を表示している（0 件のときも含む）
        case loaded
        /// 取得もキャッシュもできず、出すものがない（全画面のエラーを出す）
        case failed(AppError)
    }

    @ObservableState
    public struct State: Equatable {
        public var phase: Phase = .loading
        /// 最新の結果を出せていない理由。nil でなければ、一覧の上にバナーを出す
        public var bannerError: AppError?
        /// 検索バーの入力。変わるたびに、少し待ってから検索する
        public var searchText = ""
        /// 今出しているリポジトリの写し。購読から届いた値だけで書き換える
        public var gitRepos: [GitRepo] = []
        /// 最後に検索できた条件。同じ条件で検索し直さないために使う
        var lastQuery: SearchQuery?

        public init() {}
    }

    public enum Action: Equatable, BindableAction {
        case binding(BindingAction<State>)
        /// 画面が出た。購読を始め、まだ表示していなければ検索する
        case task
        /// エラー画面のリトライ
        case retryButtonTapped
        /// プル更新と、バナーのリトライ
        case refreshRequested
        /// 検索バーの入力から、待ち時間が過ぎた
        case searchDelayElapsed(SearchQuery)
        /// 検索の結果
        case searchResponse(SearchQuery, Result<SearchOutcome, AppError>)
        /// 購読から、今出しているリポジトリが届いた
        case gitReposChanged([GitRepo])
    }

    /// 入力が止まってから検索するまでの時間（ADR 0008）
    static let searchDelay: Duration = .milliseconds(500)

    /// 検索の Effect の id。新しい検索を始めたら、待っている検索や通信中の検索を取り消す
    enum CancelID {
        case search
    }

    @Dependency(\.gitRepoClient) var gitRepoClient
    @Dependency(\.continuousClock) var clock

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding(\.searchText):
                let query = Self._query(for: state.searchText)
                return .run { [clock = self.clock] send in
                    try await clock.sleep(for: Self.searchDelay)
                    await send(.searchDelayElapsed(query))
                }
                .cancellable(id: CancelID.search, cancelInFlight: true)

            case .binding:
                return .none

            case .task:
                let subscription = Effect<Action>.run { [gitRepoClient = self.gitRepoClient] send in
                    for await gitRepos in await gitRepoClient.gitRepos() {
                        await send(.gitReposChanged(gitRepos))
                    }
                }
                // iPhone では詳細から戻るたびに呼ばれるので、表示済みなら取得し直さない
                if state.phase == .loaded {
                    return subscription
                }
                state.phase = .loading
                return .merge(subscription, self._search(Self._query(for: state.searchText)))

            case .retryButtonTapped:
                state.phase = .loading
                return self._search(Self._query(for: state.searchText))

            case .refreshRequested:
                // 取得中も今の一覧を出したままにする。エラー画面からなら読み込み中にする
                if case .failed = state.phase {
                    state.phase = .loading
                }
                return self._search(Self._query(for: state.searchText))

            case .searchDelayElapsed(let query):
                if query == state.lastQuery {
                    return .none
                }
                if case .failed = state.phase {
                    state.phase = .loading
                }
                return self._search(query)

            case .searchResponse(let query, .success(let outcome)):
                state.lastQuery = query
                state.phase = .loaded
                switch outcome {
                case .fresh:
                    state.bannerError = nil
                case .cached(let reason):
                    state.bannerError = reason
                }
                return .none

            case .searchResponse(_, .failure(let error)):
                if state.gitRepos.isEmpty {
                    state.phase = .failed(error)
                } else {
                    // 今のデータを残して、バナーで失敗を伝える
                    state.bannerError = error
                }
                return .none

            case .gitReposChanged(let gitRepos):
                state.gitRepos = gitRepos
                return .none
            }
        }
    }

    /// 検索する。前の検索（待っているものも通信中のものも）は取り消す
    ///
    /// 取り消された検索の結果は届かない（取り消された Effect からは Action を送れない）ので、
    /// 古い結果が新しい結果を上書きすることも、取り消しによるエラーをバナーに出すこともない
    private func _search(_ query: SearchQuery) -> Effect<Action> {
        .run { [gitRepoClient = self.gitRepoClient] send in
            do throws(AppError) {
                let outcome = try await gitRepoClient.search(query)
                await send(.searchResponse(query, .success(outcome)))
            } catch {
                await send(.searchResponse(query, .failure(error)))
            }
        }
        .cancellable(id: CancelID.search, cancelInFlight: true)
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

import ComposableArchitecture
import Domain

/// アプリ全体の Reducer。一覧・詳細を子に持つ（設計書 §12.2）
///
/// - 一覧で選んだリポジトリの詳細を `detail` に、詳細カラムに積んだ詳細（似ているリポジトリから開いたもの）を `path` に持つ
/// - iPhone では `NavigationSplitView` が畳まれて一覧 → 詳細 → 積んだ詳細と並び、iPad では一覧と詳細が並ぶ。どちらもこの状態で扱う
///
/// ログインのシートとアカウントは PR 16 で足す。
/// 型を `nonisolated` にするのは、MainActor が既定のモジュールで `body` を Reducer の要件として拾わせるため（ADR 0012）
@Reducer
nonisolated public struct AppFeature {
    @ObservableState
    public struct State: Equatable {
        /// 起動の Action を受け取ったか
        public var hasLaunched = false
        public var list = GitRepoListFeature.State()
        /// 一覧で選んだリポジトリの詳細
        public var detail: GitRepoDetailFeature.State?
        /// 詳細カラムに積んだ詳細
        public var path = StackState<GitRepoDetailFeature.State>()

        /// 一覧で選んでいるリポジトリ
        public var selectedID: GitRepoID? {
            self.detail?.id
        }

        public init() {}
    }

    public enum Action: Equatable {
        /// アプリが起動した。ログインを復元する
        case launched
        /// 一覧でリポジトリを選んだ（nil は選択を外した）
        case gitRepoSelected(GitRepoID?)
        case list(GitRepoListFeature.Action)
        case detail(GitRepoDetailFeature.Action)
        case path(StackActionOf<GitRepoDetailFeature>)
    }

    @Dependency(\.authClient) var authClient

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(state: \.list, action: \.list) {
            GitRepoListFeature()
        }
        Reduce { state, action in
            switch action {
            case .launched:
                // 画面が出直しても、復元は 1 回だけにする
                if state.hasLaunched {
                    return .none
                }
                state.hasLaunched = true
                return .run { [authClient = self.authClient] _ in
                    await authClient.restore()
                }

            case .gitRepoSelected(let id):
                if id == state.selectedID {
                    return .none
                }
                // 別のリポジトリを選んだら、積んだ詳細は空にする
                state.detail = id.map { GitRepoDetailFeature.State(id: $0) }
                state.path = StackState()
                return .none

            case .list, .detail, .path:
                return .none
            }
        }
        .ifLet(\.detail, action: \.detail) {
            GitRepoDetailFeature()
        }
        .forEach(\.path, action: \.path) {
            GitRepoDetailFeature()
        }
    }
}

import ComposableArchitecture

/// アプリ全体の Reducer。一覧・詳細・ログインを子に持つ（設計書 §12.2）
///
/// 今は起動の扱いだけを持つ。子の Reducer は PR 15 以降で足す。
/// 型を `nonisolated` にするのは、MainActor が既定のモジュールで `body` を Reducer の要件として拾わせるため（ADR 0012）
@Reducer
nonisolated public struct AppFeature {
    @ObservableState
    public struct State: Equatable {
        /// 起動の Action を受け取ったか
        public var hasLaunched = false

        public init() {}
    }

    public enum Action: Equatable {
        /// アプリが起動した
        case launched
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .launched:
                state.hasLaunched = true
                return .none
            }
        }
    }
}

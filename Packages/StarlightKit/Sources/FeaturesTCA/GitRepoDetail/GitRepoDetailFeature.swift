import ComposableArchitecture
import Domain

/// リポジトリ詳細の Reducer（設計書 §12.2）
///
/// 今は表示する id だけを持つ仮のもの。購読・スター・似ているリポジトリは PR 17 で足す
@Reducer
nonisolated public struct GitRepoDetailFeature {
    @ObservableState
    public struct State: Equatable, Identifiable {
        /// 表示するリポジトリ
        public let id: GitRepoID

        public init(id: GitRepoID) {
            self.id = id
        }
    }

    public enum Action: Equatable {}

    public init() {}

    public var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}

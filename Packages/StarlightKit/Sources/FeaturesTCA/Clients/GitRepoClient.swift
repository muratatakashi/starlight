import ComposableArchitecture
import Domain

/// リポジトリの検索と、今出しているリポジトリの購読（ADR 0013）
///
/// 持ち主は `GitRepoRepository`。Reducer は `gitRepos` を購読して `State` に写し、書き換えは必ずここを通す。
/// 本物の値は App ターゲットの CompositionRoot が組み立てて渡す
///
/// 投げるエンドポイントにも既定値（`.network` を投げる）を書く。`@DependencyClient` が作る既定値は
/// 独自のエラーを投げるので、`throws(AppError)` と型が合わないため。テスト用の値で差し替えずに呼ぶと、
/// 既定値に関わらずテストの失敗として知らせる
@DependencyClient
nonisolated public struct GitRepoClient: Sendable {
    /// 検索して、今出しているリポジトリを入れ替える
    public var search: @Sendable (_ query: SearchQuery) async throws(AppError) -> SearchOutcome = { _ in
        throw .network
    }
    /// 最後の検索語で検索し直す
    public var refresh: @Sendable () async throws(AppError) -> SearchOutcome = { throw .network }
    /// 今出しているリポジトリから id で探す
    public var gitRepo: @Sendable (_ id: GitRepoID) async -> GitRepo? = { _ in nil }
    /// 今出しているリポジトリのスター状態を確かめ直す
    public var reloadStarStates: @Sendable () async -> Void
    /// 今出しているリポジトリ。購読を始めた時点の値を流し、そのあとは変わるたびに流す
    public var gitRepos: @Sendable () async -> AsyncStream<[GitRepo]> = { .finished }
}

nonisolated extension GitRepoClient: TestDependencyKey {
    public static let testValue = Self()
}

nonisolated extension DependencyValues {
    /// リポジトリの検索と購読
    public var gitRepoClient: GitRepoClient {
        get { self[GitRepoClient.self] }
        set { self[GitRepoClient.self] = newValue }
    }
}

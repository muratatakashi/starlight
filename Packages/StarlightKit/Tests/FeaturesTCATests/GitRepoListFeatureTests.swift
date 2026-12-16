import ComposableArchitecture
import Domain
import Foundation
import Testing

@testable import FeaturesTCA

/// 一覧の Reducer の状態遷移（読み込み中・表示・エラー、バナー、プル更新、購読して写す）を確かめる
///
/// MVVM 版の `GitRepoListViewModelTests` と同じ場面を `TestStore` で確かめる
@Suite struct GitRepoListFeatureTests {
    /// 最初は読み込み中（スケルトン表示）で、バナーは出さないこと
    @Test func startsLoading() {
        let state = GitRepoListFeature.State()

        #expect(state.phase == .loading)
        #expect(state.bannerError == nil)
        #expect(state.gitRepos.isEmpty)
    }

    /// 画面が出たら、購読を始めて既定の検索をし、成功したら一覧を出すこと。届いたリポジトリは State に写すこと
    @Test func taskSearchesDefaultQueryAndCopiesGitRepos() async {
        let queries = LockIsolated<[SearchQuery]>([])
        let (stream, continuation) = AsyncStream<[GitRepo]>.makeStream()
        let gitRepos = [makeGitRepo(id: 1), makeGitRepo(id: 2)]
        let store = TestStore(initialState: GitRepoListFeature.State()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { query in
                queries.withValue { $0.append(query) }
                return .fresh
            }
            $0.gitRepoClient.gitRepos = { stream }
        }

        let task = await store.send(.task)
        await store.receive(.searchResponse(.default, .success(.fresh))) {
            $0.phase = .loaded
            $0.lastQuery = .default
        }
        continuation.yield(gitRepos)
        await store.receive(.gitReposChanged(gitRepos)) {
            $0.gitRepos = gitRepos
        }
        await task.cancel()

        #expect(queries.value == [.default])
    }

    /// 購読から届くたびに、State の写しを差し替えること（詳細でのスターの変更がそのまま一覧に出る）
    @Test func gitReposChangedReplacesCopy() async {
        let (stream, continuation) = AsyncStream<[GitRepo]>.makeStream()
        let before = [makeGitRepo(id: 1, starCount: 10)]
        let after = [makeGitRepo(id: 1, starCount: 11, isStarred: true)]
        let store = TestStore(initialState: Self.loadedState()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.gitRepos = { stream }
        }

        let task = await store.send(.task)
        continuation.yield(before)
        await store.receive(.gitReposChanged(before)) {
            $0.gitRepos = before
        }
        continuation.yield(after)
        await store.receive(.gitReposChanged(after)) {
            $0.gitRepos = after
        }
        await task.cancel()
    }

    /// キャッシュを表示しているときは、取得に失敗した理由をバナーで出すこと
    @Test func showsBannerWhenShowingCache() async {
        let store = TestStore(initialState: GitRepoListFeature.State()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ in .cached(reason: .offline) }
            $0.gitRepoClient.gitRepos = { .finished }
        }

        await store.send(.task)
        await store.receive(.searchResponse(.default, .success(.cached(reason: .offline)))) {
            $0.phase = .loaded
            $0.lastQuery = .default
            $0.bannerError = .offline
        }
    }

    /// 取得に失敗してキャッシュもないときは、エラー画面にすること
    @Test func failsWhenNeitherFetchNorCacheWorks() async {
        let store = TestStore(initialState: GitRepoListFeature.State()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ throws(AppError) in throw .network }
            $0.gitRepoClient.gitRepos = { .finished }
        }

        await store.send(.task)
        await store.receive(.searchResponse(.default, .failure(.network))) {
            $0.phase = .failed(.network)
        }
    }

    /// エラー画面からリトライすると、読み込み中を経て一覧を出すこと
    @Test func retryAfterFailureGoesThroughLoading() async {
        var state = GitRepoListFeature.State()
        state.phase = .failed(.network)
        let store = TestStore(initialState: state) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ in .fresh }
        }

        await store.send(.retryButtonTapped) {
            $0.phase = .loading
        }
        await store.receive(.searchResponse(.default, .success(.fresh))) {
            $0.phase = .loaded
            $0.lastQuery = .default
        }
    }

    /// 一度読み込んだあとは、画面がもう一度出ても取得し直さないこと（iPhone で詳細から戻ったとき）
    ///
    /// 検索のエンドポイントは差し替えていないので、呼ぶとテストが失敗する
    @Test func taskDoesNotSearchOnceLoaded() async {
        let store = TestStore(initialState: Self.loadedState()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.gitRepos = { .finished }
        }

        await store.send(.task)
    }

    /// プル更新に成功したら、バナーを消すこと（更新中も一覧は出したまま）
    @Test func refreshSuccessHidesBanner() async {
        var state = Self.loadedState()
        state.bannerError = .network
        let store = TestStore(initialState: state) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ in .fresh }
        }

        await store.send(.refreshRequested)
        await store.receive(.searchResponse(.default, .success(.fresh))) {
            $0.bannerError = nil
        }
    }

    /// プル更新に失敗しても、今の一覧を出したままバナーで伝えること
    @Test func refreshFailureKeepsDataAndShowsBanner() async {
        let store = TestStore(initialState: Self.loadedState()) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ throws(AppError) in throw .network }
        }

        await store.send(.refreshRequested)
        await store.receive(.searchResponse(.default, .failure(.network))) {
            $0.bannerError = .network
        }
    }

    /// 出しているリポジトリが 1 件もないときにプル更新に失敗したら、エラー画面にすること
    @Test func refreshFailureWithoutDataFails() async {
        var state = Self.loadedState()
        state.gitRepos = []
        let store = TestStore(initialState: state) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ throws(AppError) in throw .network }
        }

        await store.send(.refreshRequested)
        await store.receive(.searchResponse(.default, .failure(.network))) {
            $0.phase = .failed(.network)
        }
    }

    /// プル更新は、検索バーに入っている検索語で検索し直すこと
    @Test func refreshUsesSearchText() async {
        let query = SearchQuery(text: "swiftui", sort: .bestMatch)
        var state = Self.loadedState()
        state.searchText = " swiftui "
        let store = TestStore(initialState: state) {
            GitRepoListFeature()
        } withDependencies: {
            $0.gitRepoClient.search = { _ in .fresh }
        }

        await store.send(.refreshRequested)
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.lastQuery = query
        }
    }

    /// 既定の検索の結果を表示している State
    static func loadedState() -> GitRepoListFeature.State {
        var state = GitRepoListFeature.State()
        state.phase = .loaded
        state.lastQuery = .default
        state.gitRepos = [makeGitRepo(id: 1)]
        return state
    }
}

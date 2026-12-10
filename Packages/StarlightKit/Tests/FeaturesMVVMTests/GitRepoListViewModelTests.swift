import Domain
import Foundation
import Testing

@testable import FeaturesMVVM

/// 一覧の ViewModel の状態遷移（読み込み中・表示・エラー、バナー、プル更新）を確かめる
@Suite struct GitRepoListViewModelTests {
    /// 最初は読み込み中（スケルトン表示）で、バナーは出さないこと
    @Test func startsLoading() {
        let viewModel = GitRepoListViewModel(repository: StubGitRepoRepository(), sleeper: StubSleeper())

        #expect(viewModel.phase == .loading)
        #expect(viewModel.isShowingBanner == false)
    }

    /// 最初の読み込みでは既定の検索をし、成功したら一覧を出すこと
    @Test func loadSearchesDefaultQuery() async {
        let repository = StubGitRepoRepository(gitReposAfterSearch: [makeGitRepo(id: 1), makeGitRepo(id: 2)])
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())

        await viewModel.load()

        #expect(repository.receivedQueries == [.default])
        #expect(viewModel.phase == .loaded)
        #expect(viewModel.isShowingBanner == false)
        #expect(viewModel.gitRepos.map(\.id) == [GitRepoID(1), GitRepoID(2)])
    }

    /// キャッシュを表示しているときは、取得に失敗した理由をバナーで出すこと
    @Test func showsBannerWhenShowingCache() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.success(.cached(reason: .offline))]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())

        await viewModel.load()

        #expect(viewModel.phase == .loaded)
        #expect(viewModel.bannerError == .offline)
    }

    /// 取得に失敗してキャッシュもないときは、エラー画面にすること
    @Test func failsWhenNeitherFetchNorCacheWorks() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.failure(.network)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())

        await viewModel.load()

        #expect(viewModel.phase == .failed(.network))
    }

    /// エラー画面からリトライすると、読み込み中を経て一覧を出すこと
    @Test func retryAfterFailureGoesThroughLoading() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.failure(.offline), .success(.fresh)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()

        var phaseWhileSearching: GitRepoListViewModel.Phase?
        repository.onSearch = { [weak viewModel] in
            phaseWhileSearching = viewModel?.phase
        }
        await viewModel.load()

        #expect(phaseWhileSearching == .loading)
        #expect(viewModel.phase == .loaded)
    }

    /// 一度読み込んだあとは、もう一度 load() を呼んでも取得し直さないこと（iPhone で詳細から戻ったとき）
    @Test func loadDoesNotRefetchOnceLoaded() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())

        await viewModel.load()
        await viewModel.load()

        #expect(repository.receivedQueries.count == 1)
    }

    /// プル更新に成功したら、バナーを消すこと（更新中も一覧は出したまま）
    @Test func pullToRefreshSuccessHidesBanner() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.success(.cached(reason: .offline)), .success(.fresh)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()

        var phaseWhileSearching: GitRepoListViewModel.Phase?
        repository.onSearch = { [weak viewModel] in
            phaseWhileSearching = viewModel?.phase
        }
        await viewModel.refresh()

        #expect(phaseWhileSearching == .loaded)
        #expect(viewModel.phase == .loaded)
        #expect(viewModel.isShowingBanner == false)
    }

    /// プル更新に失敗しても、今の一覧を出したままバナーで伝えること
    @Test func pullToRefreshFailureKeepsDataAndShowsBanner() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.success(.fresh), .failure(.network)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()

        await viewModel.refresh()

        #expect(viewModel.phase == .loaded)
        #expect(viewModel.bannerError == .network)
        #expect(viewModel.gitRepos.map(\.id) == [GitRepoID(1)])
    }

    /// 出しているリポジトリが 1 件もないときにプル更新に失敗したら、エラー画面にすること
    @Test func pullToRefreshFailureWithoutDataFails() async {
        let repository = StubGitRepoRepository(gitReposAfterSearch: [])
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        repository.searchResults = [.failure(.offline)]

        await viewModel.refresh()

        #expect(viewModel.phase == .failed(.offline))
    }

    /// プル更新は、検索バーに入っている検索語で検索し直すこと
    @Test func pullToRefreshUsesSearchText() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        viewModel.searchText = "swiftui"
        await viewModel.pendingSearch?.value

        await viewModel.refresh()

        #expect(repository.receivedQueries.last == SearchQuery(text: "swiftui", sort: .bestMatch))
    }

    /// リポジトリの一覧は Repository をそのまま参照し、コピーを持たないこと（スターの変更がそのまま一覧に出る）
    @Test func gitReposAreReadStraightFromRepository() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()

        repository.gitRepos = [makeGitRepo(id: 3, starCount: 5, isStarred: true)]

        #expect(viewModel.gitRepos == repository.gitRepos)
    }
}

/// 検索バーからの検索（入力を待つ、前の検索を取り消す、空で既定に戻る、失敗の伝え方）を確かめる
///
/// 取り消しがうまく働かないと待ちが終わらなくなるので、1 分で打ち切る
@Suite(.timeLimit(.minutes(1))) struct GitRepoListViewModelSearchTests {
    /// 入力から 0.5 秒待ってから、前後の空白を除いた検索語を一致度順で検索すること
    @Test func searchWaitsBeforeSearching() async {
        let repository = StubGitRepoRepository()
        let sleeper = StubSleeper()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: sleeper)
        await viewModel.load()

        viewModel.searchText = "  swiftui "
        await viewModel.pendingSearch?.value

        #expect(sleeper.durations == [.milliseconds(500)])
        #expect(repository.receivedQueries == [.default, SearchQuery(text: "swiftui", sort: .bestMatch)])
    }

    /// 待っている間に次の文字が入ったら、前の検索はせず、最後の検索語だけで検索すること
    @Test func typingCancelsPendingSearch() async {
        let repository = StubGitRepoRepository()
        let sleeper = StubSleeper()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: sleeper)
        await viewModel.load()
        sleeper.blockingCallCount = 1

        viewModel.searchText = "a"
        let first = viewModel.pendingSearch
        viewModel.searchText = "ab"
        await viewModel.pendingSearch?.value
        await first?.value

        #expect(repository.receivedQueries == [.default, SearchQuery(text: "ab", sort: .bestMatch)])
    }

    /// 通信中の検索を、検索語を消して取り消したとき、取り消しによるエラーはバナーに出さないこと
    ///
    /// 消すと既定の検索に戻るが、最後に検索できた条件と同じなので、新しい検索は走らない
    @Test func cancelledSearchErrorIsIgnored() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        repository.blockingSearchCount = 1

        await withCheckedContinuation { continuation in
            repository.onSearch = {
                repository.onSearch = nil
                continuation.resume()
            }
            viewModel.searchText = "a"
        }
        let first = viewModel.pendingSearch
        viewModel.searchText = ""
        await viewModel.pendingSearch?.value
        await first?.value

        #expect(repository.receivedQueries == [.default, SearchQuery(text: "a", sort: .bestMatch)])
        #expect(viewModel.phase == .loaded)
        #expect(viewModel.isShowingBanner == false)
    }

    /// 検索語を空（空白だけを含む）にしたら、既定の検索に戻ること
    @Test func emptyTextGoesBackToDefault() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        viewModel.searchText = "a"
        await viewModel.pendingSearch?.value

        viewModel.searchText = "  "
        await viewModel.pendingSearch?.value

        #expect(repository.receivedQueries.last == .default)
    }

    /// 最後に検索できた条件と同じなら、検索し直さないこと（空白の違いだけのとき）
    @Test func sameQueryIsNotSearchedAgain() async {
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        viewModel.searchText = "a"
        await viewModel.pendingSearch?.value

        viewModel.searchText = "a "
        await viewModel.pendingSearch?.value

        #expect(repository.receivedQueries == [.default, SearchQuery(text: "a", sort: .bestMatch)])
    }

    /// 検索に失敗したら（レート制限など）、今の一覧を出したままバナーで伝えること
    @Test func searchFailureKeepsListAndShowsBanner() async {
        let resetAt = Date(timeIntervalSince1970: 1_800_000_000)
        let repository = StubGitRepoRepository()
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        repository.searchResults = [.failure(.rateLimited(resetAt: resetAt))]

        viewModel.searchText = "a"
        await viewModel.pendingSearch?.value

        #expect(viewModel.phase == .loaded)
        #expect(viewModel.bannerError == .rateLimited(resetAt: resetAt))
        #expect(viewModel.gitRepos.map(\.id) == [GitRepoID(1)])
    }

    /// 検索に失敗したあとでも、次の検索に成功したらバナーを消すこと
    @Test func searchSuccessHidesBanner() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.success(.fresh), .failure(.network), .success(.fresh)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()
        viewModel.searchText = "a"
        await viewModel.pendingSearch?.value

        viewModel.searchText = "ab"
        await viewModel.pendingSearch?.value

        #expect(viewModel.isShowingBanner == false)
    }

    /// エラー画面から検索したら、読み込み中を経て結果を出すこと
    @Test func searchFromErrorScreenGoesThroughLoading() async {
        let repository = StubGitRepoRepository()
        repository.searchResults = [.failure(.network)]
        let viewModel = GitRepoListViewModel(repository: repository, sleeper: StubSleeper())
        await viewModel.load()

        var phaseWhileSearching: GitRepoListViewModel.Phase?
        repository.onSearch = { [weak viewModel] in
            phaseWhileSearching = viewModel?.phase
        }
        viewModel.searchText = "a"
        await viewModel.pendingSearch?.value

        #expect(phaseWhileSearching == .loading)
        #expect(viewModel.phase == .loaded)
    }
}

import Domain
import Testing

@testable import FeaturesMVVM

/// 画面ごとの依存（`〜Dependencies`）が、渡された依存で ViewModel を作ることを確かめる
@Suite struct ScreenDependenciesTests {
    /// 検索の前も後も、スター数 10 のリポジトリ 3 件を持つ Repository
    private func _makeRepository() -> StubGitRepoRepository {
        let gitRepos = (1...3).map { makeGitRepo(id: $0, starCount: 10) }
        return StubGitRepoRepository(gitRepos: gitRepos, gitReposAfterSearch: gitRepos)
    }

    /// 詳細の依存は、渡した id のリポジトリを出す ViewModel を作ること
    @Test func detailDependenciesUseGivenID() {
        let repository = self._makeRepository()
        let dependencies = GitRepoDetailDependencies(
            gitRepoRepository: repository,
            toggleStar: LiveToggleStarUseCase(
                authRepository: StubAuthRepository(state: .signedIn(nil)),
                gitRepoRepository: repository
            )
        )

        let viewModel = dependencies.makeViewModel(id: GitRepoID(2))

        #expect(viewModel.id == GitRepoID(2))
        #expect(viewModel.gitRepo?.id == GitRepoID(2))
    }

    /// 一覧と詳細に同じ Repository を渡せば、詳細で付けたスターが一覧に出ること（Single Source of Truth）
    @Test func listAndDetailShareRepository() async {
        let repository = self._makeRepository()
        let list = GitRepoListDependencies(gitRepoRepository: repository).makeViewModel()
        let detail = GitRepoDetailDependencies(
            gitRepoRepository: repository,
            toggleStar: LiveToggleStarUseCase(
                authRepository: StubAuthRepository(state: .signedIn(nil)),
                gitRepoRepository: repository
            )
        )
        .makeViewModel(id: GitRepoID(1))
        await list.load()

        await detail.toggleStar()

        #expect(list.gitRepos.first { $0.id == GitRepoID(1) }?.isStarred == true)
        #expect(list.gitRepos.first { $0.id == GitRepoID(1) }?.starCount == 11)
    }

    /// アカウントの依存は、渡した AuthRepository とログアウトのユースケースを使う ViewModel を作ること
    @Test func accountDependenciesUseGivenAuth() {
        let authRepository = StubAuthRepository(state: .signedIn(nil))
        let dependencies = AccountDependencies(
            authRepository: authRepository,
            signOut: LiveSignOutUseCase(authRepository: authRepository, gitRepoRepository: StubGitRepoRepository())
        )

        let viewModel = dependencies.makeViewModel()
        viewModel.signOut()

        #expect(authRepository.signOutCount == 1)
        #expect(viewModel.state == .signedOut)
    }

    /// ログインの依存は、渡したログインのユースケースを使う ViewModel を作ること
    @Test func signInDependenciesUseGivenUseCase() async {
        let signIn = StubSignInUseCase(codeResults: [.failure(.network)])
        let viewModel = SignInDependencies(signIn: signIn).makeViewModel()

        await viewModel.start()

        #expect(signIn.requestCount == 1)
        #expect(viewModel.phase == .failed(.network))
    }
}

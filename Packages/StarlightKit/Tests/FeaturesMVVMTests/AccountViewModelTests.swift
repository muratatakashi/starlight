import Domain
import Foundation
import Testing

@testable import FeaturesMVVM

/// ナビゲーションバーのアカウントのボタンの ViewModel（ログインの状態、シート、ログアウト）を確かめる
@Suite struct AccountViewModelTests {
    private func _makeViewModel(repository: StubAuthRepository) -> AccountViewModel {
        AccountViewModel(
            authRepository: repository,
            signOut: LiveSignOutUseCase(authRepository: repository, gitRepoRepository: StubGitRepoRepository())
        )
    }

    /// ログインの状態は Repository の値をそのまま返すこと
    @Test func stateComesFromRepository() {
        let user = GitHubUser(login: "octocat", avatarURL: URL(string: "https://example.com/a.png")!)
        let repository = StubAuthRepository(state: .signedIn(user))
        let viewModel = self._makeViewModel(repository: repository)

        #expect(viewModel.state == .signedIn(user))

        repository.state = .signedOut

        #expect(viewModel.state == .signedOut)
    }

    /// 起動時の復元を Repository に任せること
    @Test func restoreCallsRepository() async {
        let repository = StubAuthRepository()
        let viewModel = self._makeViewModel(repository: repository)

        await viewModel.restore()

        #expect(repository.restoreCount == 1)
    }

    /// ログインのボタンで、ログインのシートを出すこと
    @Test func signInPresentsSheet() {
        let viewModel = self._makeViewModel(repository: StubAuthRepository())

        viewModel.signIn()

        #expect(viewModel.isPresentingSignIn)
    }

    /// ログアウトすると、ログアウトの状態になり、エラーは出さないこと
    @Test func signOutSignsOut() {
        let repository = StubAuthRepository(state: .signedIn(nil))
        let viewModel = self._makeViewModel(repository: repository)

        viewModel.signOut()

        #expect(repository.signOutCount == 1)
        #expect(viewModel.state == .signedOut)
        #expect(!viewModel.isShowingSignOutError)
    }

    /// 認証情報を消せなかったら、ログアウトの状態にはなったうえで、エラーを知らせること
    @Test func signOutFailureShowsError() {
        let repository = StubAuthRepository(state: .signedIn(nil))
        repository.signOutError = .persistence
        let viewModel = self._makeViewModel(repository: repository)

        viewModel.signOut()

        #expect(viewModel.state == .signedOut)
        #expect(viewModel.isShowingSignOutError)
    }
}

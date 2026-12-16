#if DEBUG
    import Domain
    import SwiftUI

    /// プレビュー用の画面の Factory。プレビュー用の Repository とユースケースで画面を作る
    struct PreviewScreenFactory: ScreenFactory {
        private let _gitRepoRepository = PreviewGitRepoRepository()
        private let _authRepository = PreviewAuthRepository()

        var account: AccountDependencies {
            AccountDependencies(
                authRepository: self._authRepository,
                signOut: LiveSignOutUseCase(
                    authRepository: self._authRepository,
                    gitRepoRepository: self._gitRepoRepository
                )
            )
        }

        func makeList(selection: Binding<GitRepoID?>) -> GitRepoListView {
            GitRepoListView(
                dependencies: GitRepoListDependencies(gitRepoRepository: self._gitRepoRepository),
                selection: selection
            )
        }

        func makeDetail(id: GitRepoID, onSignInRequired: @escaping () -> Void) -> GitRepoDetailView {
            GitRepoDetailView(
                id: id,
                dependencies: GitRepoDetailDependencies(
                    gitRepoRepository: self._gitRepoRepository,
                    toggleStar: LiveToggleStarUseCase(
                        authRepository: self._authRepository,
                        gitRepoRepository: self._gitRepoRepository
                    )
                ),
                onSignInRequired: onSignInRequired
            )
        }

        func makeSignInSheet() -> SignInSheet {
            SignInSheet(dependencies: SignInDependencies(signIn: PreviewSignInUseCase(outcome: .signedIn)))
        }
    }
#endif

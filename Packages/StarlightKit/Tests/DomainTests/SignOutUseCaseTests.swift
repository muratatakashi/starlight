import Testing

@testable import Domain

/// ログアウトの手順（認証情報を消し、スター状態を消す）を確かめる
struct SignOutUseCaseTests {
    /// Repository の認証情報を消してログアウトの状態にし、スター状態も消すこと
    @Test func signsOutAndClearsStarStates() throws {
        let repository = StubAuthRepository()
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = LiveSignOutUseCase(authRepository: repository, gitRepoRepository: gitRepoRepository)

        try useCase.signOut()

        #expect(repository.signOutCount == 1)
        #expect(repository.state == .signedOut)
        #expect(gitRepoRepository.clearStarStatesCount == 1)
    }

    /// 認証情報を消すのに失敗したら、そのエラーを投げること。それでもスター状態は消すこと
    /// （この起動の間はログアウトの状態になるので、前の人のスターを出したままにしない）
    @Test func signOutErrorIsThrownAfterClearingStarStates() {
        let repository = StubAuthRepository()
        repository.signOutError = .persistence
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = LiveSignOutUseCase(authRepository: repository, gitRepoRepository: gitRepoRepository)

        #expect(throws: AppError.persistence) {
            try useCase.signOut()
        }
        #expect(gitRepoRepository.clearStarStatesCount == 1)
    }
}

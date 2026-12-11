import Testing

@testable import Domain

/// ログアウトの手順を確かめる
struct SignOutUseCaseTests {
    /// Repository の認証情報を消し、ログアウトの状態にすること
    @Test func signsOut() throws {
        let repository = StubAuthRepository()
        let useCase = LiveSignOutUseCase(authRepository: repository)

        try useCase.signOut()

        #expect(repository.signOutCount == 1)
        #expect(repository.state == .signedOut)
    }

    /// 消すのに失敗したら、そのエラーを投げること
    @Test func signOutErrorIsThrown() {
        let repository = StubAuthRepository()
        repository.signOutError = .persistence
        let useCase = LiveSignOutUseCase(authRepository: repository)

        #expect(throws: AppError.persistence) {
            try useCase.signOut()
        }
    }
}

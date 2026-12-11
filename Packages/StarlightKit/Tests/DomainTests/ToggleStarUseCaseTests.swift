import Testing

@testable import Domain

/// スターの付け外しの手順（ログインを確かめてから Repository に任せる）を確かめる
struct ToggleStarUseCaseTests {
    /// ログインしていれば、Repository にスターの付け外しを任せること
    @Test func setsStarWhenSignedIn() async throws {
        let authRepository = StubAuthRepository()
        try await authRepository.signIn(with: .sample)
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = LiveToggleStarUseCase(authRepository: authRepository, gitRepoRepository: gitRepoRepository)

        try await useCase.setStarred(true, id: GitRepoID(1))

        #expect(gitRepoRepository.receivedSetStarred == [.init(isStarred: true, id: GitRepoID(1))])
    }

    /// ログインしていなければ、Repository を呼ばずに `.unauthorized` を投げること（画面はログインのシートを出す）
    @Test func throwsUnauthorizedWhenSignedOut() async {
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = LiveToggleStarUseCase(authRepository: StubAuthRepository(), gitRepoRepository: gitRepoRepository)

        await #expect(throws: AppError.unauthorized) {
            try await useCase.setStarred(true, id: GitRepoID(1))
        }
        #expect(gitRepoRepository.receivedSetStarred.isEmpty)
    }

    /// Repository のエラー（保存の失敗、トークンの失効など）は、そのまま伝えること
    @Test func passesRepositoryError() async throws {
        let authRepository = StubAuthRepository()
        try await authRepository.signIn(with: .sample)
        let gitRepoRepository = StarStateRecordingRepository()
        gitRepoRepository.setStarredError = .offline
        let useCase = LiveToggleStarUseCase(authRepository: authRepository, gitRepoRepository: gitRepoRepository)

        await #expect(throws: AppError.offline) {
            try await useCase.setStarred(true, id: GitRepoID(1))
        }
    }
}

import Domain

/// GitHub をスターの保存先にする（段階 2。ADR 0004）。
/// スター状態はリポジトリごとに確かめ（`StarStatusChecker`）、付け外しは `StarService` で送る。
/// トークンは `AuthRepository.authorized` から受け取り、更新の決まりを通す（ADR 0011）
final class GitHubStarStore: StarStore {
    private let _checker: StarStatusChecker
    private let _service: any StarService
    private let _authRepository: any AuthRepository

    init(checker: StarStatusChecker, service: any StarService, authRepository: any AuthRepository) {
        self._checker = checker
        self._service = service
        self._authRepository = authRepository
    }

    var isCountedInStarCount: Bool {
        true
    }

    func loadStates(for targets: [GitRepoID: String]) async -> [GitRepoID: Bool] {
        await self._checker.check(targets)
    }

    func save(isStarred: Bool, id: GitRepoID, fullName: String) async throws(AppError) {
        try await self._authRepository.authorized { accessToken throws(AppError) in
            try await self._service.setStarred(isStarred, fullName: fullName, accessToken: accessToken)
        }
    }
}

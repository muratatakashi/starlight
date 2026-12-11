/// スターの付け外しの手順（ADR 0003）。ログインしているかを確かめてから、Repository に任せる
@MainActor
public protocol ToggleStarUseCase: AnyObject {
    /// スターを付ける（`true`）・外す（`false`）。ログインしていなければ `.unauthorized` を投げ、何もしない
    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError)
}

/// `ToggleStarUseCase` の実装
public final class LiveToggleStarUseCase: ToggleStarUseCase {
    private let _authRepository: any AuthRepository
    private let _gitRepoRepository: any GitRepoRepository

    public init(authRepository: any AuthRepository, gitRepoRepository: any GitRepoRepository) {
        self._authRepository = authRepository
        self._gitRepoRepository = gitRepoRepository
    }

    public func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
        // ログインしていないと GitHub にスターを送れない。表示を先に変えてから戻すより、送る前に止める
        guard case .signedIn = self._authRepository.state else {
            throw .unauthorized
        }
        try await self._gitRepoRepository.setStarred(isStarred, id: id)
    }
}

/// ログアウトの手順（ADR 0003）。認証情報を消し、出しているスター状態を消す
@MainActor
public protocol SignOutUseCase: AnyObject {
    /// 認証情報とスター状態を消し、ログアウトの状態にする。認証情報を消すのに失敗してもログアウトの状態にはなり、エラーを投げる
    func signOut() throws(AppError)
}

/// `SignOutUseCase` の実装
public final class LiveSignOutUseCase: SignOutUseCase {
    private let _authRepository: any AuthRepository
    private let _gitRepoRepository: any GitRepoRepository

    public init(authRepository: any AuthRepository, gitRepoRepository: any GitRepoRepository) {
        self._authRepository = authRepository
        self._gitRepoRepository = gitRepoRepository
    }

    public func signOut() throws(AppError) {
        // 認証情報を消すのに失敗しても、この起動の間はログアウトの状態になる。前の人のスターを出したままにしない
        defer {
            self._gitRepoRepository.clearStarStates()
        }
        try self._authRepository.signOut()
    }
}

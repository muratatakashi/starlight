/// ログアウトの手順（ADR 0003）。
/// 今は認証情報を消すだけ。スター状態を GitHub に移したら（PR 9）、端末に残したスター状態もここで消す
@MainActor
public protocol SignOutUseCase: AnyObject {
    /// 認証情報を消し、ログアウトの状態にする。消すのに失敗してもログアウトの状態にはなり、エラーを投げる
    func signOut() throws(AppError)
}

/// `SignOutUseCase` の実装
public final class LiveSignOutUseCase: SignOutUseCase {
    private let _authRepository: any AuthRepository

    public init(authRepository: any AuthRepository) {
        self._authRepository = authRepository
    }

    public func signOut() throws(AppError) {
        try self._authRepository.signOut()
    }
}

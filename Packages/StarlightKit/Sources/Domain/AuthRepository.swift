import Observation

/// ログインの状態
public enum AuthState: Equatable, Sendable {
    /// ログインしていない
    case signedOut
    /// ログインしている。ユーザーをまだ取れていない（起動直後・オフライン）ときは nil
    case signedIn(GitHubUser?)
}

/// ログインの状態と認証情報の Single Source of Truth。実装は `@Observable` なクラスにする（ADR 0005・0011）
@MainActor
public protocol AuthRepository: AnyObject, Observable {
    /// 今のログインの状態
    var state: AuthState { get }

    /// 起動時に呼ぶ。保存済みの認証情報で `GET /user` を呼び、401 なら認証情報を消してログアウトの状態にする。
    /// それ以外の失敗（オフラインなど）では、認証情報を残してログインの状態のままにする
    func restore() async

    /// Device Flow で受け取った認証情報を保存し、ユーザーを取ってログインの状態にする
    func signIn(with credential: AuthCredential) async throws(AppError)

    /// 認証情報を消し、ログアウトの状態にする。消すのに失敗しても、この起動の間はログアウトの状態にする
    func signOut() throws(AppError)
}

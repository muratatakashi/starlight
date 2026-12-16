import ComposableArchitecture
import Domain

/// ログインの状態の購読と復元（ADR 0013）
@DependencyClient
nonisolated public struct AuthClient: Sendable {
    /// ログインの状態。購読を始めた時点の値を流し、そのあとは変わるたびに流す
    public var state: @Sendable () async -> AsyncStream<AuthState> = { .finished }
    /// 保存しておいた認証情報からログインの状態を戻す
    public var restore: @Sendable () async -> Void
}

nonisolated extension AuthClient: TestDependencyKey {
    public static let testValue = Self()
}

nonisolated extension DependencyValues {
    /// ログインの状態
    public var authClient: AuthClient {
        get { self[AuthClient.self] }
        set { self[AuthClient.self] = newValue }
    }
}

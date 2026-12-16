import ComposableArchitecture
import Domain

// 投げるエンドポイントに既定値を書く理由は `GitRepoClient` を見る

/// ログイン（Device Flow）のユースケースを包む。手順は `Domain` の `SignInUseCase` が持つ（ADR 0003・0013）
@DependencyClient
nonisolated public struct SignInClient: Sendable {
    /// コードを取る
    public var requestCode: @Sendable () async throws(AppError) -> DeviceAuthorization = {
        throw .network
    }
    /// 使う人がブラウザで許可するのを待つ
    public var waitForAuthorization:
        @Sendable (_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome = { _ in
            throw .network
        }
}

/// ログアウトのユースケースを包む
@DependencyClient
nonisolated public struct SignOutClient: Sendable {
    /// ログアウトし、スター状態を消す
    public var signOut: @Sendable () async throws(AppError) -> Void = { throw .network }
}

/// スターの付け外しのユースケースを包む。ログインの確認とロールバックは `Domain` の `ToggleStarUseCase` が持つ
@DependencyClient
nonisolated public struct ToggleStarClient: Sendable {
    /// スターを付け外しする
    public var setStarred: @Sendable (_ isStarred: Bool, _ id: GitRepoID) async throws(AppError) -> Void = { _, _ in
        throw .network
    }
}

nonisolated extension SignInClient: TestDependencyKey {
    public static let testValue = Self()
}

nonisolated extension SignOutClient: TestDependencyKey {
    public static let testValue = Self()
}

nonisolated extension ToggleStarClient: TestDependencyKey {
    public static let testValue = Self()
}

nonisolated extension DependencyValues {
    /// ログイン
    public var signInClient: SignInClient {
        get { self[SignInClient.self] }
        set { self[SignInClient.self] = newValue }
    }

    /// ログアウト
    public var signOutClient: SignOutClient {
        get { self[SignOutClient.self] }
        set { self[SignOutClient.self] = newValue }
    }

    /// スターの付け外し
    public var toggleStarClient: ToggleStarClient {
        get { self[ToggleStarClient.self] }
        set { self[ToggleStarClient.self] = newValue }
    }
}

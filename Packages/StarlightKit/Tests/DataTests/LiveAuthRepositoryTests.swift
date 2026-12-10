import Domain
import Foundation
import Testing

@testable import Data

/// ログイン状態の持ち方（起動時の復元・ログイン・ログアウト）を確かめる。保存先と通信は Stub で置き換える
struct LiveAuthRepositoryTests {
    private static let _credential = AuthCredential(
        accessToken: "ghu_1",
        accessTokenExpiresAt: nil,
        refreshToken: nil,
        refreshTokenExpiresAt: nil
    )
    private static let _user = GitHubUser(login: "octocat", avatarURL: URL(string: "https://avatars.example.com/u/1")!)

    // MARK: - 起動時

    /// 保存済みの認証情報がなければ、ログアウトの状態で始まること
    @Test func startsSignedOutWithoutCredential() {
        let repository = LiveAuthRepository.make(tokenStore: StubTokenStore(), userSource: StubUserRemoteDataSource([]))

        #expect(repository.state == .signedOut)
    }

    /// 保存済みの認証情報があれば、ユーザーを確かめる前からログインの状態で始まること（起動直後にログインを促さないため）
    @Test func startsSignedInWithCredential() {
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential),
            userSource: StubUserRemoteDataSource([])
        )

        #expect(repository.state == .signedIn(nil))
    }

    /// 保存先を読めなければ、ログアウトの状態で始まること
    @Test func startsSignedOutWhenLoadFails() {
        let tokenStore = StubTokenStore(Self._credential)
        tokenStore.failsOnLoad = true

        let repository = LiveAuthRepository.make(tokenStore: tokenStore, userSource: StubUserRemoteDataSource([]))

        #expect(repository.state == .signedOut)
    }

    /// 復元すると、保存済みのアクセストークンで `GET /user` を呼び、ユーザーを状態に入れること
    @Test func restoreFetchesUser() async {
        let userSource = StubUserRemoteDataSource([.success(Self._user)])
        let repository = LiveAuthRepository.make(tokenStore: StubTokenStore(Self._credential), userSource: userSource)

        await repository.restore()

        #expect(repository.state == .signedIn(Self._user))
        #expect(userSource.receivedAccessTokens == ["ghu_1"])
    }

    /// 復元で 401 が返ったら、認証情報を消してログアウトの状態にすること
    @Test func restoreSignsOutOnUnauthorized() async {
        let tokenStore = StubTokenStore(Self._credential)
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            userSource: StubUserRemoteDataSource([.failure(.unauthorized)])
        )

        await repository.restore()

        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    /// 復元で 401 以外のエラー（オフラインなど）なら、認証情報を残し、ログインの状態のままにすること
    @Test(arguments: [AppError.offline, .network, .invalidResponse(statusCode: 500)])
    func restoreKeepsSignedInOnOtherErrors(error: AppError) async {
        let tokenStore = StubTokenStore(Self._credential)
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            userSource: StubUserRemoteDataSource([.failure(error)])
        )

        await repository.restore()

        #expect(repository.state == .signedIn(nil))
        #expect(tokenStore.credential == Self._credential)
    }

    /// 認証情報がなければ、復元しても通信しないこと
    @Test func restoreDoesNothingWhenSignedOut() async {
        let userSource = StubUserRemoteDataSource([.success(Self._user)])
        let repository = LiveAuthRepository.make(tokenStore: StubTokenStore(), userSource: userSource)

        await repository.restore()

        #expect(repository.state == .signedOut)
        #expect(userSource.receivedAccessTokens.isEmpty)
    }

    // MARK: - ログイン

    /// ログインすると、認証情報を保存し、ユーザーを取ってログインの状態にすること
    @Test func signInSavesCredentialAndFetchesUser() async throws {
        let tokenStore = StubTokenStore()
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            userSource: StubUserRemoteDataSource([.success(Self._user)])
        )

        try await repository.signIn(with: Self._credential)

        #expect(repository.state == .signedIn(Self._user))
        #expect(tokenStore.credential == Self._credential)
    }

    /// 保存に失敗したら、`.persistence` を投げてログアウトの状態のままにすること
    @Test func signInFailsWhenSaveFails() async {
        let tokenStore = StubTokenStore()
        tokenStore.failsOnSave = true
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            userSource: StubUserRemoteDataSource([.success(Self._user)])
        )

        await #expect(throws: AppError.persistence) {
            try await repository.signIn(with: Self._credential)
        }
        #expect(repository.state == .signedOut)
    }

    /// ログイン直後のユーザーの取得で 401 なら、認証情報を消して `.unauthorized` を投げること
    @Test func signInFailsOnUnauthorized() async {
        let tokenStore = StubTokenStore()
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            userSource: StubUserRemoteDataSource([.failure(.unauthorized)])
        )

        await #expect(throws: AppError.unauthorized) {
            try await repository.signIn(with: Self._credential)
        }
        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    /// ユーザーの取得が 401 以外で失敗しても、ログインは成功として扱うこと（トークンは取れている）
    @Test func signInSucceedsWithoutUserOnNetworkError() async throws {
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(),
            userSource: StubUserRemoteDataSource([.failure(.offline)])
        )

        try await repository.signIn(with: Self._credential)

        #expect(repository.state == .signedIn(nil))
    }

    // MARK: - ログアウト

    /// ログアウトすると、認証情報を消してログアウトの状態にすること
    @Test func signOutDeletesCredential() async throws {
        let tokenStore = StubTokenStore(Self._credential)
        let repository = LiveAuthRepository.make(tokenStore: tokenStore, userSource: StubUserRemoteDataSource([]))

        try repository.signOut()

        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    /// 消すのに失敗しても、この起動の間はログアウトの状態にし、`.persistence` を投げること
    @Test func signOutStillSignsOutWhenDeleteFails() {
        let tokenStore = StubTokenStore(Self._credential)
        tokenStore.failsOnDelete = true
        let repository = LiveAuthRepository.make(tokenStore: tokenStore, userSource: StubUserRemoteDataSource([]))

        #expect(throws: AppError.persistence) {
            try repository.signOut()
        }
        #expect(repository.state == .signedOut)
    }
}

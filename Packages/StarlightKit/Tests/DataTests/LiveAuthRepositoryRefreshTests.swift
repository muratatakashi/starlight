import Domain
import Foundation
import Testing

@testable import Data

/// アクセストークンの更新（期限前の更新・401 での更新・同時の更新・拒否）を確かめる（ADR 0011）。
/// 時計と通信は Stub で置き換え、待たずに確かめる
struct LiveAuthRepositoryRefreshTests {
    private static let _now = LiveAuthRepository.testNow
    private static let _user = GitHubUser(login: "octocat", avatarURL: URL(string: "https://avatars.example.com/u/1")!)

    /// アクセストークンが `accessTokenExpiresIn` 秒後に切れる 1 組
    private static func _credential(
        _ suffix: String,
        accessTokenExpiresIn: TimeInterval = 8 * 60 * 60,
        refreshTokenExpiresIn: TimeInterval = 180 * 24 * 60 * 60
    ) -> AuthCredential {
        AuthCredential(
            accessToken: "ghu_\(suffix)",
            accessTokenExpiresAt: Self._now.addingTimeInterval(accessTokenExpiresIn),
            refreshToken: "ghr_\(suffix)",
            refreshTokenExpiresAt: Self._now.addingTimeInterval(refreshTokenExpiresIn)
        )
    }

    /// 受け取ったトークンをそのまま返す操作
    private func _token(_ repository: LiveAuthRepository) async throws(AppError) -> String {
        try await repository.authorized { token throws(AppError) in token }
    }

    // MARK: - 期限前の更新

    /// 期限まで 5 分より長ければ、更新せずに今のトークンを使うこと
    @Test func usesCurrentTokenWhenNotExpiring() async throws {
        let deviceFlow = StubDeviceFlowService()
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old", accessTokenExpiresIn: 5 * 60 + 1)),
            deviceFlow: deviceFlow
        )

        #expect(try await self._token(repository) == "ghu_old")
        #expect(deviceFlow.receivedRefreshTokens.isEmpty)
    }

    /// 期限まで 5 分以内なら、先に更新して新しいトークンを使い、新しい 1 組を保存すること
    @Test func refreshesWhenExpiringWithinFiveMinutes() async throws {
        let tokenStore = StubTokenStore(Self._credential("old", accessTokenExpiresIn: 5 * 60))
        let deviceFlow = StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        let repository = LiveAuthRepository.make(tokenStore: tokenStore, deviceFlow: deviceFlow)

        #expect(try await self._token(repository) == "ghu_new")
        #expect(deviceFlow.receivedRefreshTokens == ["ghr_old"])
        #expect(tokenStore.credential == Self._credential("new"))
    }

    /// 期限のないトークンは、更新しないこと
    @Test func neverRefreshesNonExpiringToken() async throws {
        let deviceFlow = StubDeviceFlowService()
        let credential = AuthCredential(
            accessToken: "gho_1",
            accessTokenExpiresAt: nil,
            refreshToken: nil,
            refreshTokenExpiresAt: nil
        )
        let repository = LiveAuthRepository.make(tokenStore: StubTokenStore(credential), deviceFlow: deviceFlow)

        #expect(try await self._token(repository) == "gho_1")
        #expect(deviceFlow.receivedRefreshTokens.isEmpty)
    }

    /// 同時に 2 回求めても、更新は 1 回だけで、両方に新しいトークンを返すこと
    /// （リフレッシュトークンは 1 回使うと無効になるため）
    @Test func coalescesConcurrentRefreshes() async throws {
        let deviceFlow = StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old", accessTokenExpiresIn: 0)),
            deviceFlow: deviceFlow
        )

        async let first = self._token(repository)
        async let second = self._token(repository)
        let tokens = try await [first, second]

        #expect(tokens == ["ghu_new", "ghu_new"])
        #expect(deviceFlow.receivedRefreshTokens == ["ghr_old"])
    }

    /// 更新が終わったあと、次の期限が近づけばもう一度更新できること（走っている更新を残したままにしない）
    @Test func refreshesAgainAfterPreviousRefreshFinished() async throws {
        let deviceFlow = StubDeviceFlowService(
            refreshResults: [
                .success(Self._credential("second", accessTokenExpiresIn: 0)),
                .success(Self._credential("third")),
            ]
        )
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("first", accessTokenExpiresIn: 0)),
            deviceFlow: deviceFlow
        )

        #expect(try await self._token(repository) == "ghu_second")
        #expect(try await self._token(repository) == "ghu_third")
        #expect(deviceFlow.receivedRefreshTokens == ["ghr_first", "ghr_second"])
    }

    // MARK: - 401 での更新

    /// 401 が返ったら、1 回だけ更新して新しいトークンでやり直すこと
    @Test func retriesOnceWithRefreshedTokenAfterUnauthorized() async throws {
        let deviceFlow = StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            deviceFlow: deviceFlow
        )
        var receivedTokens: [String] = []

        let result = try await repository.authorized { token throws(AppError) in
            receivedTokens.append(token)
            guard token == "ghu_new" else {
                throw .unauthorized
            }
            return "ok"
        }

        #expect(result == "ok")
        #expect(receivedTokens == ["ghu_old", "ghu_new"])
        #expect(deviceFlow.receivedRefreshTokens == ["ghr_old"])
    }

    /// 更新したあとも 401 なら、ログアウトの状態にして `.unauthorized` を投げること
    @Test func signsOutWhenStillUnauthorizedAfterRefresh() async {
        let tokenStore = StubTokenStore(Self._credential("old"))
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            deviceFlow: StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        )

        await #expect(throws: AppError.unauthorized) {
            try await repository.authorized { _ throws(AppError) -> String in throw .unauthorized }
        }
        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    /// 401 以外のエラーは、更新せずにそのまま伝えること
    @Test func passesOtherErrorsWithoutRefreshing() async {
        let deviceFlow = StubDeviceFlowService()
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            deviceFlow: deviceFlow
        )

        await #expect(throws: AppError.offline) {
            try await repository.authorized { _ throws(AppError) -> String in throw .offline }
        }
        #expect(deviceFlow.receivedRefreshTokens.isEmpty)
        #expect(repository.state == .signedIn(nil))
    }

    // MARK: - 更新できないとき

    /// 更新を拒否されたら、ログアウトの状態にして `.unauthorized` を投げること
    @Test func signsOutWhenRefreshRejected() async {
        let tokenStore = StubTokenStore(Self._credential("old", accessTokenExpiresIn: 0))
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            deviceFlow: StubDeviceFlowService(refreshResults: [.failure(.unauthorized)])
        )

        await #expect(throws: AppError.unauthorized) { try await self._token(repository) }
        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    /// リフレッシュトークンも切れていたら、通信せずにログアウトの状態にすること
    @Test func signsOutWhenRefreshTokenExpired() async {
        let deviceFlow = StubDeviceFlowService()
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old", accessTokenExpiresIn: -10, refreshTokenExpiresIn: 0)),
            deviceFlow: deviceFlow
        )

        await #expect(throws: AppError.unauthorized) { try await self._token(repository) }
        #expect(repository.state == .signedOut)
        #expect(deviceFlow.receivedRefreshTokens.isEmpty)
    }

    /// 更新が通信のエラー（オフラインなど）で失敗したら、認証情報を残してそのエラーを投げること
    @Test func keepsCredentialWhenRefreshFailsByNetwork() async {
        let credential = Self._credential("old", accessTokenExpiresIn: 0)
        let tokenStore = StubTokenStore(credential)
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            deviceFlow: StubDeviceFlowService(refreshResults: [.failure(.offline)])
        )

        await #expect(throws: AppError.offline) { try await self._token(repository) }
        #expect(repository.state == .signedIn(nil))
        #expect(tokenStore.credential == credential)
    }

    /// 新しい 1 組を保存できなくても、この起動の間は新しいトークンで続けること
    /// （古いリフレッシュトークンはもう使えないので、古い 1 組には戻さない）
    @Test func usesNewTokenEvenWhenSaveFails() async throws {
        let tokenStore = StubTokenStore(Self._credential("old", accessTokenExpiresIn: 0))
        tokenStore.failsOnSave = true
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            deviceFlow: StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        )

        #expect(try await self._token(repository) == "ghu_new")
        #expect(try await self._token(repository) == "ghu_new")
    }

    /// 更新の途中でログアウトしたら、更新の結果を捨ててログアウトのままにすること
    @Test func discardsRefreshResultAfterSignOut() async throws {
        let tokenStore = StubTokenStore(Self._credential("old", accessTokenExpiresIn: 0))
        let repository = LiveAuthRepository.make(
            tokenStore: tokenStore,
            deviceFlow: StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        )

        async let token = self._token(repository)
        await Task.yield()
        try repository.signOut()

        let result: Result<String, AppError>
        do {
            result = .success(try await token)
        } catch {
            result = .failure(error as? AppError ?? .network)
        }
        #expect(result == .failure(.unauthorized))
        #expect(repository.state == .signedOut)
        #expect(tokenStore.credential == nil)
    }

    // MARK: - 起動時

    /// 起動時の確認でも、期限が切れていれば先に更新すること（Step 35 で確かめる流れ）
    @Test func restoreRefreshesExpiredToken() async {
        let userSource = StubUserRemoteDataSource([.success(Self._user)])
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old", accessTokenExpiresIn: -60)),
            userSource: userSource,
            deviceFlow: StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        )

        await repository.restore()

        #expect(repository.state == .signedIn(Self._user))
        #expect(userSource.receivedAccessTokens == ["ghu_new"])
    }

    /// 更新してもユーザー名は残ること（更新でログインの状態が揺れない）
    @Test func refreshKeepsUser() async throws {
        let repository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            userSource: StubUserRemoteDataSource([.success(Self._user)]),
            deviceFlow: StubDeviceFlowService(refreshResults: [.success(Self._credential("new"))])
        )
        await repository.restore()

        _ = try await repository.authorized { token throws(AppError) in
            guard token == "ghu_new" else {
                throw .unauthorized
            }
            return token
        }

        #expect(repository.state == .signedIn(Self._user))
    }
}

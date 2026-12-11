import Domain
import Foundation
import Testing

@testable import Data

/// Device Flow のクライアント（コードの取得・トークンのポーリング・トークンの更新）を確かめる。
/// 通信は Stub で置き換え、実ネットワークには出ない
struct DeviceFlowClientTests {
    /// テストで使う「今」の時刻
    nonisolated private static let _now = Date(timeIntervalSince1970: 1_000_000)

    private func _client(for response: StubURLProtocol.Response) -> (DeviceFlowClient, URL) {
        let baseURL = StubURLProtocol.register(response)
        let client = DeviceFlowClient(
            clientID: "client-1",
            baseURL: baseURL,
            session: StubURLProtocol.makeSession(),
            now: { Self._now }
        )
        return (client, baseURL)
    }

    private func _json(_ text: String, statusCode: Int = 200) -> StubURLProtocol.Response {
        .success(StubHTTPResponse(statusCode: statusCode, body: Data(text.utf8)))
    }

    /// 送った本文（フォームの形）を、名前と値の組にして返す
    private func _form(for baseURL: URL) throws -> [String: String] {
        let body = try #require(StubURLProtocol.receivedBody(for: baseURL))
        var components = URLComponents()
        components.percentEncodedQuery = try #require(String(bytes: body, encoding: .utf8))
        let items = try #require(components.queryItems)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    // MARK: - コードの取得

    /// コードの取得は `login/device/code` に POST し、client ID とスコープを送ること
    @Test func requestsDeviceCodeWithClientIDAndScope() async throws {
        let (client, baseURL) = self._client(for: self._json(Self._deviceCodeBody))

        _ = try await client.requestDeviceCode(scope: "public_repo")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/login/device/code")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(try self._form(for: baseURL) == ["client_id": "client-1", "scope": "public_repo"])
    }

    /// コードの応答を読み、期限を受け取った時刻からの時刻にすること
    @Test func decodesDeviceCode() async throws {
        let (client, _) = self._client(for: self._json(Self._deviceCodeBody))

        let authorization = try await client.requestDeviceCode(scope: "public_repo")

        #expect(
            authorization
                == DeviceAuthorization(
                    deviceCode: "device-1",
                    userCode: "WDJB-MJHT",
                    verificationURI: URL(string: "https://github.com/login/device")!,
                    expiresAt: Self._now.addingTimeInterval(900),
                    interval: 5
                )
        )
    }

    // MARK: - ポーリング

    /// ポーリングは `login/oauth/access_token` に POST し、device code と Device Flow の grant_type を送ること
    @Test func pollsWithDeviceCodeGrant() async throws {
        let (client, baseURL) = self._client(for: self._json(#"{"error":"authorization_pending"}"#))

        _ = try await client.pollToken(deviceCode: "device-1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/login/oauth/access_token")
        #expect(
            try self._form(for: baseURL) == [
                "client_id": "client-1",
                "device_code": "device-1",
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
            ]
        )
    }

    /// 許可されたら、期限付きのトークンの 1 組を返すこと（期限は受け取った時刻から）
    @Test func pollReturnsExpiringCredential() async throws {
        let (client, _) = self._client(for: self._json(Self._expiringTokenBody))

        let result = try await client.pollToken(deviceCode: "device-1")

        #expect(result == .authorized(Self._expiringCredential))
    }

    /// 期限のないトークンなら、期限とリフレッシュトークンを nil にすること
    @Test func pollReturnsNonExpiringCredential() async throws {
        let (client, _) = self._client(
            for: self._json(#"{"access_token":"gho_1","token_type":"bearer","scope":"public_repo"}"#)
        )

        let result = try await client.pollToken(deviceCode: "device-1")

        #expect(
            result
                == .authorized(
                    AuthCredential(
                        accessToken: "gho_1",
                        accessTokenExpiresAt: nil,
                        refreshToken: nil,
                        refreshTokenExpiresAt: nil
                    )
                )
        )
    }

    /// ポーリングのエラーコードを、それぞれの結果に変換すること
    @Test(arguments: [
        (#"{"error":"authorization_pending"}"#, DeviceTokenPollResult.pending),
        (#"{"error":"slow_down","interval":10}"#, DeviceTokenPollResult.slowDown(interval: 10)),
        (#"{"error":"expired_token"}"#, DeviceTokenPollResult.expired),
        (#"{"error":"access_denied"}"#, DeviceTokenPollResult.denied),
    ])
    func pollMapsErrorCodes(body: String, expected: DeviceTokenPollResult) async throws {
        let (client, _) = self._client(for: self._json(body))

        #expect(try await client.pollToken(deviceCode: "device-1") == expected)
    }

    /// 想定していないエラーコード（Device Flow が無効など）は、`.invalidResponse` にすること
    @Test func pollUnknownErrorBecomesInvalidResponse() async throws {
        let (client, _) = self._client(for: self._json(#"{"error":"device_flow_disabled"}"#))

        await #expect(throws: AppError.invalidResponse(statusCode: 200)) {
            try await client.pollToken(deviceCode: "device-1")
        }
    }

    // MARK: - 更新

    /// 更新は `login/oauth/access_token` に POST し、リフレッシュトークンと refresh_token の grant_type を送ること
    @Test func refreshSendsRefreshTokenGrant() async throws {
        let (client, baseURL) = self._client(for: self._json(Self._expiringTokenBody))

        _ = try await client.refresh(refreshToken: "ghr_old")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/login/oauth/access_token")
        #expect(
            try self._form(for: baseURL) == [
                "client_id": "client-1",
                "grant_type": "refresh_token",
                "refresh_token": "ghr_old",
            ]
        )
    }

    /// 更新に成功したら、新しい 1 組を返すこと
    @Test func refreshReturnsNewCredential() async throws {
        let (client, _) = self._client(for: self._json(Self._expiringTokenBody))

        #expect(try await client.refresh(refreshToken: "ghr_old") == Self._expiringCredential)
    }

    /// 更新を拒否されたら（リフレッシュトークンが無効・期限切れなど）、`.unauthorized` にすること
    @Test func refreshRejectionBecomesUnauthorized() async throws {
        let (client, _) = self._client(for: self._json(#"{"error":"bad_refresh_token"}"#))

        await #expect(throws: AppError.unauthorized) {
            try await client.refresh(refreshToken: "ghr_old")
        }
    }

    // MARK: - 共通

    /// どのリクエストにも client secret を送らないこと（Device Flow では要らない。ADR 0005）
    @Test func neverSendsClientSecret() async throws {
        let (deviceClient, deviceURL) = self._client(for: self._json(Self._deviceCodeBody))
        let (pollClient, pollURL) = self._client(for: self._json(#"{"error":"authorization_pending"}"#))
        let (refreshClient, refreshURL) = self._client(for: self._json(Self._expiringTokenBody))

        _ = try await deviceClient.requestDeviceCode(scope: "public_repo")
        _ = try await pollClient.pollToken(deviceCode: "device-1")
        _ = try await refreshClient.refresh(refreshToken: "ghr_old")

        for baseURL in [deviceURL, pollURL, refreshURL] {
            #expect(try self._form(for: baseURL)["client_secret"] == nil)
        }
    }

    /// 2xx 以外のステータスは、`.invalidResponse` にすること
    @Test func nonSuccessStatusBecomesInvalidResponse() async throws {
        let (client, _) = self._client(for: self._json("{}", statusCode: 503))

        await #expect(throws: AppError.invalidResponse(statusCode: 503)) {
            try await client.requestDeviceCode(scope: "public_repo")
        }
    }

    /// 通信できない状態なら `.offline`、それ以外の通信エラーなら `.network` にすること
    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, AppError.offline),
        (URLError.Code.timedOut, AppError.network),
    ])
    func urlErrorIsMapped(code: URLError.Code, expected: AppError) async throws {
        let (client, _) = self._client(for: .failure(URLError(code)))

        await #expect(throws: expected) {
            try await client.pollToken(deviceCode: "device-1")
        }
    }

    /// 応答の形が不正なら、`.decoding` にすること
    @Test func malformedBodyBecomesDecoding() async throws {
        let (client, _) = self._client(for: self._json("not json"))

        await #expect(throws: AppError.decoding) {
            try await client.requestDeviceCode(scope: "public_repo")
        }
    }

    // MARK: - データ

    private static let _deviceCodeBody = """
        {"device_code":"device-1","user_code":"WDJB-MJHT","verification_uri":"https://github.com/login/device",\
        "expires_in":900,"interval":5}
        """

    private static let _expiringTokenBody = """
        {"access_token":"ghu_1","expires_in":28800,"refresh_token":"ghr_1","refresh_token_expires_in":15897600,\
        "token_type":"bearer","scope":""}
        """

    private static let _expiringCredential = AuthCredential(
        accessToken: "ghu_1",
        accessTokenExpiresAt: Self._now.addingTimeInterval(28_800),
        refreshToken: "ghr_1",
        refreshTokenExpiresAt: Self._now.addingTimeInterval(15_897_600)
    )
}

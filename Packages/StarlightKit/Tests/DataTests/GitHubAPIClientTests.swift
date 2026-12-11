import Domain
import Foundation
import Testing

@testable import Data

/// GitHub の API の呼び出し（リクエストの組み立てと、応答をエラーに変換するところ）を確かめる。
/// 通信は Stub で置き換え、実ネットワークには出ない
struct GitHubAPIClientTests {
    /// テストで使う「今」の時刻
    nonisolated private static let _now = Date(timeIntervalSince1970: 1_000_000)

    private func _client(for response: StubURLProtocol.Response) -> (GitHubAPIClient, URL) {
        let baseURL = StubURLProtocol.register(response)
        let client = GitHubAPIClient(baseURL: baseURL, session: StubURLProtocol.makeSession(), now: { Self._now })
        return (client, baseURL)
    }

    private func _get(_ client: GitHubAPIClient) async throws(AppError) -> Data {
        try await client.get(path: "search/repositories", queryItems: [URLQueryItem(name: "q", value: "a b")])
    }

    // MARK: - リクエスト

    /// 成功したら、受け取った中身をそのまま返すこと
    @Test func returnsBodyOnSuccess() async throws {
        let body = Data("{}".utf8)
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: 200, body: body)))

        #expect(try await self._get(client) == body)
    }

    /// 土台の URL にパスとクエリを付けて、GET で呼ぶこと
    @Test func buildsURLFromPathAndQuery() async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 200)))

        _ = try await self._get(client)

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(request.httpMethod == "GET")
        #expect(components.path == "/search/repositories")
        #expect(components.queryItems == [URLQueryItem(name: "q", value: "a b")])
    }

    /// GitHub が勧めるヘッダ（Accept と API のバージョン）を付けること
    @Test func sendsGitHubHeaders() async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 200)))

        _ = try await self._get(client)

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2026-03-10")
    }

    /// タイムアウトを 15 秒にし、URLCache を使わずに毎回取りにいくこと（キャッシュは自前で持つ。ADR 0008）
    @Test func usesTimeoutAndIgnoresURLCache() async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 200)))

        _ = try await self._get(client)

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.timeoutInterval == 15)
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    /// アクセストークンを渡したら、Bearer の Authorization ヘッダを付けること
    @Test func sendsBearerTokenWhenGiven() async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 200)))

        _ = try await client.get(path: "user", accessToken: "ghu_1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ghu_1")
    }

    /// アクセストークンを渡さなければ、Authorization ヘッダを付けないこと（ログインせずに検索するため）
    @Test func sendsNoAuthorizationWithoutToken() async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 200)))

        _ = try await self._get(client)

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    /// 本文のない PUT・DELETE を、GitHub の共通のヘッダとアクセストークン付きで送り、`Content-Length: 0` を付けること
    @Test(arguments: [GitHubAPIClient.Method.put, .delete])
    func sendsMethodWithoutBody(method: GitHubAPIClient.Method) async throws {
        let (client, baseURL) = self._client(for: .success(StubHTTPResponse(statusCode: 204)))

        try await client.send(method, path: "user/starred/octocat/hello", accessToken: "ghu_1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == method.rawValue)
        #expect(request.url?.path() == "/user/starred/octocat/hello")
        #expect(request.value(forHTTPHeaderField: "Content-Length") == "0")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ghu_1")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == GitHubAPIClient.apiVersion)
    }

    /// PUT・DELETE でも、GET と同じくステータスコードをエラーに変換すること
    @Test func sendConvertsStatusToError() async {
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: 401)))

        await #expect(throws: AppError.unauthorized) {
            try await client.send(.put, path: "user/starred/octocat/hello", accessToken: "ghu_1")
        }
    }

    /// 既定の土台の URL が GitHub の API であること
    @Test func usesGitHubAPIByDefault() {
        #expect(GitHubAPIClient.defaultBaseURL.absoluteString == "https://api.github.com")
    }

    // MARK: - ステータスコード

    /// 401 はログインのエラー、404 は見つからないエラーにすること
    @Test(arguments: [(401, AppError.unauthorized), (404, AppError.notFound)])
    func mapsKnownStatusCodes(statusCode: Int, expected: AppError) async {
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: statusCode)))

        await #expect(throws: expected) {
            try await self._get(client)
        }
    }

    /// ほかの 2xx 以外のステータスコードは、サーバーの応答のエラーにすること
    @Test(arguments: [199, 304, 403, 422, 500, 503])
    func throwsInvalidResponseForOtherStatusCodes(statusCode: Int) async {
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: statusCode)))

        await #expect(throws: AppError.invalidResponse(statusCode: statusCode)) {
            try await self._get(client)
        }
    }

    // MARK: - レート制限

    /// 403 / 429 で残りが 0 なら、`x-ratelimit-reset`（UTC のエポック秒）の時刻まで使えないレート制限のエラーにすること
    @Test(arguments: [403, 429])
    func readsResetTimeWhenRemainingIsZero(statusCode: Int) async {
        let headers = ["x-ratelimit-remaining": "0", "x-ratelimit-reset": "1000300"]
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: statusCode, headers: headers)))

        await #expect(throws: AppError.rateLimited(resetAt: Date(timeIntervalSince1970: 1_000_300))) {
            try await self._get(client)
        }
    }

    /// `retry-after` があれば、今からその秒数たった時刻まで使えないレート制限のエラーにすること
    @Test(arguments: [403, 429])
    func readsRetryAfter(statusCode: Int) async {
        let headers = ["retry-after": "60"]
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: statusCode, headers: headers)))

        await #expect(throws: AppError.rateLimited(resetAt: Self._now.addingTimeInterval(60))) {
            try await self._get(client)
        }
    }

    /// 429 で時刻が分からないときも、レート制限のエラーにすること（時刻は nil）
    @Test func treats429WithoutHeadersAsRateLimited() async {
        let (client, _) = self._client(for: .success(StubHTTPResponse(statusCode: 429)))

        await #expect(throws: AppError.rateLimited(resetAt: nil)) {
            try await self._get(client)
        }
    }

    // MARK: - 通信のエラー

    /// つながっていないときのエラーは、オフラインのエラーにすること
    @Test(arguments: [URLError.Code.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed])
    func throwsOfflineWhenNotConnected(code: URLError.Code) async {
        let (client, _) = self._client(for: .failure(URLError(code)))

        await #expect(throws: AppError.offline) {
            try await self._get(client)
        }
    }

    /// それ以外の通信のエラー（タイムアウトを含む）は、ネットワークのエラーにすること
    @Test(arguments: [URLError.Code.timedOut, .cannotFindHost, .badServerResponse])
    func throwsNetworkForOtherURLErrors(code: URLError.Code) async {
        let (client, _) = self._client(for: .failure(URLError(code)))

        await #expect(throws: AppError.network) {
            try await self._get(client)
        }
    }
}

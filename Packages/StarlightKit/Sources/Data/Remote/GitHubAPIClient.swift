import Domain
import Foundation

/// GitHub の REST API を呼ぶ。リクエストの共通の設定と、応答を `AppError` に変換するところを受け持つ
struct GitHubAPIClient: Sendable {
    /// GitHub の API の土台の URL
    static let defaultBaseURL = URL(string: "https://api.github.com")!
    /// 使う API のバージョン（`X-GitHub-Api-Version`）
    static let apiVersion = "2026-03-10"
    /// 通信のタイムアウト（秒）
    static let timeout: TimeInterval = 15

    private let _baseURL: URL
    private let _session: URLSession
    private let _now: @Sendable () -> Date

    init(
        baseURL: URL = GitHubAPIClient.defaultBaseURL,
        session: URLSession = .shared,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self._baseURL = baseURL
        self._session = session
        self._now = now
    }

    /// 本文を送らないメソッド（スターの付け外しで使う）
    enum Method: String, Sendable {
        case put = "PUT"
        case delete = "DELETE"
    }

    /// GET で呼び、2xx なら中身を返す
    /// - Parameters:
    ///   - path: 土台の URL からのパス（例: `search/repositories`）
    ///   - queryItems: クエリ
    ///   - accessToken: ログインしているときのアクセストークン。nil ならログインせずに呼ぶ
    func get(
        path: String,
        queryItems: [URLQueryItem] = [],
        accessToken: String? = nil
    ) async throws(AppError) -> Data {
        var url = self._baseURL.appending(path: path)
        if !queryItems.isEmpty {
            url.append(queryItems: queryItems)
        }
        var request = self._request(url: url, method: "GET", accessToken: accessToken)
        // オフラインのときの表示は自前のキャッシュが受け持つ。URLCache が古い応答を返して
        // 取得に成功したことにならないよう、毎回取りにいく（ADR 0008）
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try await self._perform(request)
    }

    /// 本文のない PUT・DELETE を送る。2xx なら成功
    /// - Parameters:
    ///   - method: 送るメソッド
    ///   - path: 土台の URL からのパス（例: `user/starred/octocat/hello`）
    ///   - accessToken: アクセストークン
    func send(_ method: Method, path: String, accessToken: String) async throws(AppError) {
        var request = self._request(
            url: self._baseURL.appending(path: path),
            method: method.rawValue,
            accessToken: accessToken
        )
        // GitHub は、本文のない PUT に `Content-Length: 0` を求めている
        request.setValue("0", forHTTPHeaderField: "Content-Length")
        _ = try await self._perform(request)
    }

    /// 共通のヘッダとタイムアウトを付けたリクエストを作る
    private func _request(url: URL, method: String, accessToken: String?) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = Self.timeout
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "X-GitHub-Api-Version")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// リクエストを送り、2xx なら中身を返す。それ以外は `AppError` に変換する
    private func _perform(_ request: URLRequest) async throws(AppError) -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self._session.data(for: request)
        } catch let error as URLError {
            throw Self.appError(from: error)
        } catch {
            throw .network
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw .network
        }
        if let error = self._appError(from: httpResponse) {
            throw error
        }
        return data
    }

    /// ステータスコードとヘッダをエラーに変換する。2xx なら nil
    private func _appError(from response: HTTPURLResponse) -> AppError? {
        let statusCode = response.statusCode
        if 200 <= statusCode && statusCode < 300 {
            return nil
        }
        switch statusCode {
        case 401:
            return .unauthorized
        case 404:
            return .notFound
        case 403, 429:
            if let resetAt = self._rateLimitResetTime(from: response) {
                return .rateLimited(resetAt: resetAt)
            }
            // 429 は時刻が分からなくてもレート制限。403 はほかの理由（権限など）もあるので区別しない
            return statusCode == 429 ? .rateLimited(resetAt: nil) : .invalidResponse(statusCode: statusCode)
        default:
            return .invalidResponse(statusCode: statusCode)
        }
    }

    /// レート制限が解ける時刻を読む。
    /// `retry-after`（秒）があればそれを優先し、なければ残りが 0 のときの `x-ratelimit-reset`（UTC のエポック秒）を使う
    private func _rateLimitResetTime(from response: HTTPURLResponse) -> Date? {
        if let retryAfter = response.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init) {
            return self._now().addingTimeInterval(retryAfter)
        }
        guard
            response.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0",
            let reset = response.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(TimeInterval.init)
        else {
            return nil
        }
        return Date(timeIntervalSince1970: reset)
    }

    /// 通信できない状態だけを `.offline` にし、それ以外（タイムアウトを含む）は `.network` にする。
    /// Device Flow のクライアントも同じ変換を使う
    static func appError(from error: URLError) -> AppError {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            .offline
        default:
            .network
        }
    }
}

import Domain
import Foundation
import os

/// GitHub の Device Flow を呼ぶ。client secret はどのリクエストにも送らない（ADR 0005・0011）
struct DeviceFlowClient: DeviceFlowService, Sendable {
    /// GitHub のログインの土台の URL（API の `api.github.com` とは別）
    static let defaultBaseURL = URL(string: "https://github.com")!

    private static let _logger = Logger(subsystem: "StarlightKit", category: "DeviceFlowClient")

    private let _clientID: String
    private let _baseURL: URL
    private let _session: URLSession
    private let _now: @Sendable () -> Date

    init(
        clientID: String,
        baseURL: URL = DeviceFlowClient.defaultBaseURL,
        session: URLSession = .shared,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self._clientID = clientID
        self._baseURL = baseURL
        self._session = session
        self._now = now
    }

    func requestDeviceCode(scope: String) async throws(AppError) -> DeviceAuthorization {
        let receivedAt = self._now()
        let data = try await self._post(path: "login/device/code", form: ["scope": scope])
        let dto: DeviceCodeDTO = try Self._decode(data)
        return DeviceAuthorization(
            deviceCode: dto.deviceCode,
            userCode: dto.userCode,
            verificationURI: try dto.verificationURI,
            expiresAt: receivedAt.addingTimeInterval(TimeInterval(dto.expiresIn)),
            interval: dto.interval
        )
    }

    func pollToken(deviceCode: String) async throws(AppError) -> DeviceTokenPollResult {
        let receivedAt = self._now()
        let data = try await self._post(
            path: "login/oauth/access_token",
            form: ["device_code": deviceCode, "grant_type": "urn:ietf:params:oauth:grant-type:device_code"]
        )
        let dto: TokenDTO = try Self._decode(data)
        switch dto.error {
        case nil:
            return .authorized(try Self._credential(from: dto, receivedAt: receivedAt))
        case "authorization_pending":
            return .pending
        case "slow_down":
            guard let interval = dto.interval else {
                throw .decoding
            }
            return .slowDown(interval: interval)
        case "expired_token":
            return .expired
        case "access_denied":
            return .denied
        case let error?:
            // client ID の誤り、Device Flow が無効など。アプリの設定の問題なので、使う人には通信の失敗として見せる
            Self._logger.error("Device Flow のエラー: \(error, privacy: .public)")
            throw .invalidResponse(statusCode: 200)
        }
    }

    func refresh(refreshToken: String) async throws(AppError) -> AuthCredential {
        let receivedAt = self._now()
        let data = try await self._post(
            path: "login/oauth/access_token",
            form: ["grant_type": "refresh_token", "refresh_token": refreshToken]
        )
        let dto: TokenDTO = try Self._decode(data)
        if let error = dto.error {
            // リフレッシュトークンが無効・期限切れなど。ログインし直してもらうしかない（ADR 0011）
            Self._logger.error("トークンを更新できませんでした: \(error, privacy: .public)")
            throw .unauthorized
        }
        return try Self._credential(from: dto, receivedAt: receivedAt)
    }

    /// フォームの形で POST し、2xx なら中身を返す。client ID はここで足す
    private func _post(path: String, form: [String: String]) async throws(AppError) -> Data {
        var components = URLComponents()
        let items = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        components.queryItems = ([URLQueryItem(name: "client_id", value: self._clientID)] + items)
            .sorted { $0.name < $1.name }

        var request = URLRequest(url: self._baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.timeoutInterval = GitHubAPIClient.timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data((components.percentEncodedQuery ?? "").utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self._session.data(for: request)
        } catch let error as URLError {
            throw GitHubAPIClient.appError(from: error)
        } catch {
            throw .network
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw .network
        }
        guard 200 <= httpResponse.statusCode && httpResponse.statusCode < 300 else {
            throw .invalidResponse(statusCode: httpResponse.statusCode)
        }
        return data
    }

    private static func _decode<T: Decodable>(_ data: Data) throws(AppError) -> T {
        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return try decoder.decode(T.self, from: data)
        } catch {
            Self._logger.error("Device Flow の応答を読めませんでした: \(String(describing: error), privacy: .public)")
            throw .decoding
        }
    }

    /// トークンの応答を 1 組にする。期限は受け取った時刻からの時刻にする
    private static func _credential(from dto: TokenDTO, receivedAt: Date) throws(AppError) -> AuthCredential {
        guard let accessToken = dto.accessToken else {
            throw .decoding
        }
        return AuthCredential(
            accessToken: accessToken,
            accessTokenExpiresAt: dto.expiresIn.map { receivedAt.addingTimeInterval(TimeInterval($0)) },
            refreshToken: dto.refreshToken,
            refreshTokenExpiresAt: dto.refreshTokenExpiresIn.map { receivedAt.addingTimeInterval(TimeInterval($0)) }
        )
    }
}

/// `login/device/code` の応答
private struct DeviceCodeDTO: Decodable {
    let deviceCode: String
    let userCode: String
    let verificationUri: String
    let expiresIn: Int
    let interval: Int

    var verificationURI: URL {
        get throws(AppError) {
            guard let url = URL(string: self.verificationUri) else {
                throw .decoding
            }
            return url
        }
    }
}

/// `login/oauth/access_token` の応答。成功なら `accessToken`、失敗なら `error` が入る
private struct TokenDTO: Decodable {
    let accessToken: String?
    let expiresIn: Int?
    let refreshToken: String?
    let refreshTokenExpiresIn: Int?
    let error: String?
    let interval: Int?
}

import Foundation
import Synchronization

/// テスト用の URLProtocol。URL ごとに応答を登録し、実ネットワークには出ない。
/// テストが並列に動いても混ざらないよう、テストごとに別の URL を使う
nonisolated final class StubURLProtocol: URLProtocol {
    typealias Response = Result<StubHTTPResponse, URLError>

    private static let _responses = Mutex<[String: Response]>([:])
    private static let _requests = Mutex<[String: URLRequest]>([:])
    private static let _bodies = Mutex<[String: Data]>([:])

    /// テスト用の土台の URL を作り、その下へのリクエストに返す応答を登録する。
    /// 土台の URL の下ならパスやクエリが何でも同じ応答を返す
    static func register(_ response: Response) -> URL {
        let host = "\(UUID().uuidString.lowercased()).stub.example.com"
        Self._responses.withLock { $0[host] = response }
        return URL(string: "https://\(host)")!
    }

    /// その土台の URL に最後に届いたリクエスト
    static func receivedRequest(for baseURL: URL) -> URLRequest? {
        Self._requests.withLock { $0[baseURL.host() ?? ""] }
    }

    /// その土台の URL に最後に届いたリクエストの本文。URLProtocol には本文がストリームで届くので、読んで取っておく
    static func receivedBody(for baseURL: URL) -> Data? {
        Self._bodies.withLock { $0[baseURL.host() ?? ""] }
    }

    /// Stub だけを通す URLSession
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = self.request.url, let host = url.host() else {
            self.client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self._requests.withLock { $0[host] = self.request }
        let body = self.request.httpBody ?? self.request.httpBodyStream.map(Self._readAll)
        Self._bodies.withLock { $0[host] = body }
        let response = Self._responses.withLock { $0[host] } ?? .failure(URLError(.resourceUnavailable))

        switch response {
        case .success(let success):
            let httpResponse = HTTPURLResponse(
                url: url,
                statusCode: success.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: success.headers
            )!
            self.client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: success.body)
            self.client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            self.client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func _readAll(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard 0 < count else {
                break
            }
            data.append(buffer, count: count)
        }
        return data
    }
}

/// Stub が返す HTTP の応答
nonisolated struct StubHTTPResponse: Sendable {
    var statusCode: Int
    var headers: [String: String] = [:]
    var body = Data()
}

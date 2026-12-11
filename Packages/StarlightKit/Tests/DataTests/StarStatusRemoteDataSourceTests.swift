import Domain
import Foundation
import Testing

@testable import Data

/// 1 件のスター状態の確認（`GET /user/starred/{owner}/{repo}`）を確かめる。通信は Stub で置き換える
struct StarStatusRemoteDataSourceTests {
    private func _source(for response: StubURLProtocol.Response) -> (GitHubStarStatusRemoteDataSource, URL) {
        let baseURL = StubURLProtocol.register(response)
        let client = GitHubAPIClient(baseURL: baseURL, session: StubURLProtocol.makeSession())
        return (GitHubStarStatusRemoteDataSource(client: client), baseURL)
    }

    /// `GET /user/starred/{owner}/{repo}` をアクセストークン付きで呼び、204 ならスター済みとすること
    @Test func noContentMeansStarred() async throws {
        let (source, baseURL) = self._source(for: .success(StubHTTPResponse(statusCode: 204)))

        let isStarred = try await source.isStarred(fullName: "octocat/hello", accessToken: "ghu_1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == "GET")
        #expect(request.url?.path() == "/user/starred/octocat/hello")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ghu_1")
        #expect(isStarred)
    }

    /// 404 ならスターなしとすること（エラーにしない）
    @Test func notFoundMeansNotStarred() async throws {
        let (source, _) = self._source(for: .success(StubHTTPResponse(statusCode: 404)))

        let isStarred = try await source.isStarred(fullName: "octocat/hello", accessToken: "ghu_1")

        #expect(!isStarred)
    }

    /// それ以外の失敗は、そのままエラーとして伝えること
    @Test(arguments: [
        (StubURLProtocol.Response.success(StubHTTPResponse(statusCode: 401)), AppError.unauthorized),
        (.success(StubHTTPResponse(statusCode: 500)), .invalidResponse(statusCode: 500)),
        (.failure(URLError(.notConnectedToInternet)), .offline),
    ])
    func passesOtherErrors(response: StubURLProtocol.Response, expected: AppError) async {
        let (source, _) = self._source(for: response)

        await #expect(throws: expected) {
            try await source.isStarred(fullName: "octocat/hello", accessToken: "ghu_1")
        }
    }
}

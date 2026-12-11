import Domain
import Foundation
import Testing

@testable import Data

/// ログイン中のユーザーの取得（`GET /user`）を確かめる。通信は Stub で置き換える
struct UserRemoteDataSourceTests {
    private func _source(for response: StubURLProtocol.Response) -> (GitHubUserRemoteDataSource, URL) {
        let baseURL = StubURLProtocol.register(response)
        let client = GitHubAPIClient(baseURL: baseURL, session: StubURLProtocol.makeSession())
        return (GitHubUserRemoteDataSource(client: client), baseURL)
    }

    /// `GET /user` をアクセストークン付きで呼び、login 名とアバターを読むこと
    @Test func fetchesUserWithToken() async throws {
        let body = #"{"login":"octocat","id":1,"avatar_url":"https://avatars.example.com/u/1"}"#
        let (source, baseURL) = self._source(for: .success(StubHTTPResponse(statusCode: 200, body: Data(body.utf8))))

        let user = try await source.fetchUser(accessToken: "ghu_1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.url?.path() == "/user")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ghu_1")
        #expect(user == GitHubUser(login: "octocat", avatarURL: URL(string: "https://avatars.example.com/u/1")!))
    }

    /// 401 は `.unauthorized` のまま伝えること
    @Test func passesUnauthorized() async throws {
        let (source, _) = self._source(for: .success(StubHTTPResponse(statusCode: 401)))

        await #expect(throws: AppError.unauthorized) {
            try await source.fetchUser(accessToken: "ghu_1")
        }
    }

    /// 応答の形が不正なら `.decoding` にすること
    @Test func malformedBodyBecomesDecoding() async throws {
        let (source, _) = self._source(for: .success(StubHTTPResponse(statusCode: 200, body: Data("{}".utf8))))

        await #expect(throws: AppError.decoding) {
            try await source.fetchUser(accessToken: "ghu_1")
        }
    }
}

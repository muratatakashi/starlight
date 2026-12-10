import Domain
import Foundation
import Testing

@testable import Data

/// 検索の呼び出し（検索の条件から組み立てる URL と、返す中身）を確かめる。通信は Stub で置き換える
struct SearchRemoteDataSourceTests {
    private func _search(
        _ query: SearchQuery,
        response: StubHTTPResponse = StubHTTPResponse(statusCode: 200)
    ) async throws -> (Data, URLComponents) {
        let baseURL = StubURLProtocol.register(.success(response))
        let dataSource = GitHubSearchRemoteDataSource(
            client: GitHubAPIClient(baseURL: baseURL, session: StubURLProtocol.makeSession())
        )
        let data = try await dataSource.search(query)
        let url = try #require(StubURLProtocol.receivedRequest(for: baseURL)?.url)
        return (data, try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)))
    }

    /// 検索の API を呼び、届いた中身をそのまま返すこと（デコードは呼び出し側で行う）
    @Test func returnsRawBody() async throws {
        let body = Data("{\"total_count\": 0, \"items\": []}".utf8)

        let response = StubHTTPResponse(statusCode: 200, body: body)

        let (data, components) = try await self._search(.default, response: response)

        #expect(data == body)
        #expect(components.path == "/search/repositories")
    }

    /// スターの多い順なら、検索語に `sort=stars` と `order=desc` を付けること
    @Test func sortsByStarsDescending() async throws {
        let (_, components) = try await self._search(.default)

        #expect(
            components.queryItems == [
                URLQueryItem(name: "q", value: "language:swift stars:>1000"),
                URLQueryItem(name: "sort", value: "stars"),
                URLQueryItem(name: "order", value: "desc"),
            ]
        )
    }

    /// 一致度の高い順なら、並び順を付けずに GitHub の既定に任せること
    @Test func leavesSortToGitHubForBestMatch() async throws {
        let (_, components) = try await self._search(SearchQuery(text: "swiftui", sort: .bestMatch))

        #expect(components.queryItems == [URLQueryItem(name: "q", value: "swiftui")])
    }

    /// API のエラーは、そのまま投げること
    @Test func propagatesAPIErrors() async {
        await #expect(throws: AppError.rateLimited(resetAt: nil)) {
            try await self._search(.default, response: StubHTTPResponse(statusCode: 429))
        }
    }
}

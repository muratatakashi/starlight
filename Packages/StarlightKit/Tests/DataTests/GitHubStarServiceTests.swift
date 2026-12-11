import Domain
import Foundation
import Testing

@testable import Data

/// GitHub でのスターの付け外し（`PUT` / `DELETE /user/starred/{owner}/{repo}`）を確かめる。通信は Stub で置き換える
struct GitHubStarServiceTests {
    private func _service(for response: StubURLProtocol.Response) -> (GitHubStarService, URL) {
        let baseURL = StubURLProtocol.register(response)
        let client = GitHubAPIClient(baseURL: baseURL, session: StubURLProtocol.makeSession())
        return (GitHubStarService(client: client), baseURL)
    }

    /// スターを付けるときは PUT、外すときは DELETE を、`/user/starred/{owner}/{repo}` にトークン付きで送ること
    @Test(arguments: [(true, "PUT"), (false, "DELETE")])
    func sendsMethodForState(isStarred: Bool, method: String) async throws {
        let (service, baseURL) = self._service(for: .success(StubHTTPResponse(statusCode: 204)))

        try await service.setStarred(isStarred, fullName: "octocat/hello", accessToken: "ghu_1")

        let request = try #require(StubURLProtocol.receivedRequest(for: baseURL))
        #expect(request.httpMethod == method)
        #expect(request.url?.path() == "/user/starred/octocat/hello")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ghu_1")
    }

    /// 失敗はそのまま伝えること（401 は更新とログアウトの判断に、404 はリポジトリがないことに使う）
    @Test(arguments: [(401, AppError.unauthorized), (404, AppError.notFound), (500, .invalidResponse(statusCode: 500))])
    func passesErrors(statusCode: Int, expected: AppError) async {
        let (service, _) = self._service(for: .success(StubHTTPResponse(statusCode: statusCode)))

        await #expect(throws: expected) {
            try await service.setStarred(true, fullName: "octocat/hello", accessToken: "ghu_1")
        }
    }
}

import Domain
import Foundation

/// 検索の取得元。テストでは差し替える
protocol SearchRemoteDataSource: AnyObject {
    /// 検索して、生の応答の `Data` を返す
    func search(_ query: SearchQuery) async throws(AppError) -> Data
}

/// GitHub の検索の API（`GET /search/repositories`）で検索する
final class GitHubSearchRemoteDataSource: SearchRemoteDataSource {
    private let _client: GitHubAPIClient

    init(client: GitHubAPIClient = GitHubAPIClient()) {
        self._client = client
    }

    func search(_ query: SearchQuery) async throws(AppError) -> Data {
        try await self._client.get(path: "search/repositories", queryItems: Self._queryItems(for: query))
    }

    /// 検索の条件をクエリにする。一致度の高い順は GitHub の既定なので、並び順を付けない
    private static func _queryItems(for query: SearchQuery) -> [URLQueryItem] {
        var items = [URLQueryItem(name: "q", value: query.text)]
        switch query.sort {
        case .stars:
            items.append(URLQueryItem(name: "sort", value: "stars"))
            items.append(URLQueryItem(name: "order", value: "desc"))
        case .bestMatch:
            break
        }
        return items
    }
}

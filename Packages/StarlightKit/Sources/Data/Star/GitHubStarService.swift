import Domain

/// GitHub でスターを付け外しする操作。テストでは差し替える
protocol StarService: AnyObject {
    /// `fullName`（`owner/repo`）のスターを、`isStarred` の状態にする
    func setStarred(_ isStarred: Bool, fullName: String, accessToken: String) async throws(AppError)
}

/// `PUT` / `DELETE /user/starred/{owner}/{repo}` でスターを付け外しする（ADR 0004）。どちらも成功すると 204 が返る
final class GitHubStarService: StarService {
    private let _client: GitHubAPIClient

    init(client: GitHubAPIClient = GitHubAPIClient()) {
        self._client = client
    }

    func setStarred(_ isStarred: Bool, fullName: String, accessToken: String) async throws(AppError) {
        let method: GitHubAPIClient.Method = isStarred ? .put : .delete
        try await self._client.send(method, path: "user/starred/\(fullName)", accessToken: accessToken)
    }
}

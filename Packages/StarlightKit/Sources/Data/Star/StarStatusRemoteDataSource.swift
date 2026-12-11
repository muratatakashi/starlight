import Domain
import Foundation

/// 1 件のスター状態の取り出し口。テストでは差し替える
protocol StarStatusRemoteDataSource: AnyObject {
    /// ログイン中のユーザーが、`fullName`（`owner/repo`）にスターを付けているか
    func isStarred(fullName: String, accessToken: String) async throws(AppError) -> Bool
}

/// `GET /user/starred/{owner}/{repo}` でスター状態を確かめる（ADR 0006）
final class GitHubStarStatusRemoteDataSource: StarStatusRemoteDataSource {
    private let _client: GitHubAPIClient

    init(client: GitHubAPIClient = GitHubAPIClient()) {
        self._client = client
    }

    func isStarred(fullName: String, accessToken: String) async throws(AppError) -> Bool {
        do {
            // 付いていれば 204、付いていなければ 404 が返る
            _ = try await self._client.get(path: "user/starred/\(fullName)", accessToken: accessToken)
            return true
        } catch .notFound {
            return false
        }
    }
}

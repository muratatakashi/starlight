import Domain
import Foundation
import os

/// ログイン中のユーザーの取得元。テストでは差し替える
protocol UserRemoteDataSource: AnyObject {
    /// アクセストークンの持ち主を取る
    func fetchUser(accessToken: String) async throws(AppError) -> GitHubUser
}

/// GitHub の API（`GET /user`）でユーザーを取る
final class GitHubUserRemoteDataSource: UserRemoteDataSource {
    private static let _logger = Logger(subsystem: "StarlightKit", category: "GitHubUserRemoteDataSource")

    private let _client: GitHubAPIClient

    init(client: GitHubAPIClient = GitHubAPIClient()) {
        self._client = client
    }

    func fetchUser(accessToken: String) async throws(AppError) -> GitHubUser {
        let data = try await self._client.get(path: "user", accessToken: accessToken)
        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let dto = try decoder.decode(UserDTO.self, from: data)
            guard let avatarURL = URL(string: dto.avatarUrl) else {
                throw AppError.decoding
            }
            return GitHubUser(login: dto.login, avatarURL: avatarURL)
        } catch {
            Self._logger.error("ユーザーの応答を読めませんでした: \(String(describing: error), privacy: .public)")
            throw .decoding
        }
    }
}

/// `GET /user` の応答のうち使うところ
private struct UserDTO: Decodable {
    let login: String
    let avatarUrl: String
}

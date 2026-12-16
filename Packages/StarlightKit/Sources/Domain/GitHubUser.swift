import Foundation

/// ログインしている GitHub のユーザー
nonisolated public struct GitHubUser: Equatable, Sendable {
    public let login: String
    public let avatarURL: URL

    public init(login: String, avatarURL: URL) {
        self.login = login
        self.avatarURL = avatarURL
    }
}

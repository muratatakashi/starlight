import Foundation

/// リポジトリの持ち主（ユーザーまたは組織）
nonisolated public struct GitRepoOwner: Hashable, Sendable {
    public let login: String
    public let avatarURL: URL

    public init(login: String, avatarURL: URL) {
        self.login = login
        self.avatarURL = avatarURL
    }
}

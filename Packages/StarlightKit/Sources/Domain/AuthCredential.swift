import Foundation

/// ログインで受け取った認証情報の 1 組。更新するとすべてが新しい値に替わるので、まとめて保存する（ADR 0011）
nonisolated public struct AuthCredential: Codable, Equatable, Sendable {
    /// API を呼ぶときに送るアクセストークン
    public let accessToken: String
    /// アクセストークンが切れる時刻。期限のないトークンなら nil
    public let accessTokenExpiresAt: Date?
    /// アクセストークンを更新するためのリフレッシュトークン。期限のないトークンなら nil
    public let refreshToken: String?
    /// リフレッシュトークンが切れる時刻。期限のないトークンなら nil
    public let refreshTokenExpiresAt: Date?

    public init(
        accessToken: String,
        accessTokenExpiresAt: Date?,
        refreshToken: String?,
        refreshTokenExpiresAt: Date?
    ) {
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
        self.refreshTokenExpiresAt = refreshTokenExpiresAt
    }
}

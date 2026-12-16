/// 画面に出すリポジトリの値（GitHub の「repository」）。
/// 設計パターンの Repository と区別するため `GitRepo` と呼ぶ（ADR 0009）。
/// スター数とスター状態は、自分のスター操作を反映した後の値を持つ
nonisolated public struct GitRepo: Identifiable, Hashable, Sendable {
    public let id: GitRepoID
    /// `owner/name` の形の名前
    public let fullName: String
    public let owner: GitRepoOwner
    public let description: String?
    /// 主な言語。GitHub が判定できなかったリポジトリでは nil
    public let language: String?
    public let topics: [String]
    public let forksCount: Int
    /// 表示するスター数（`StarCount.resolve` で求めた値）
    public let starCount: Int
    public let isStarred: Bool

    public init(
        id: GitRepoID,
        fullName: String,
        owner: GitRepoOwner,
        description: String?,
        language: String?,
        topics: [String],
        forksCount: Int,
        starCount: Int,
        isStarred: Bool
    ) {
        self.id = id
        self.fullName = fullName
        self.owner = owner
        self.description = description
        self.language = language
        self.topics = topics
        self.forksCount = forksCount
        self.starCount = starCount
        self.isStarred = isStarred
    }
}

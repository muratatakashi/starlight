import Foundation

@testable import Domain

/// テスト用にリポジトリを作る。指定しない項目は選定に影響しない値にする
func makeGitRepo(
    id: Int,
    language: String? = nil,
    topics: [String] = [],
    starCount: Int = 0,
    isStarred: Bool = false
) -> GitRepo {
    GitRepo(
        id: GitRepoID(id),
        fullName: "owner\(id)/repo\(id)",
        owner: GitRepoOwner(login: "owner\(id)", avatarURL: URL(string: "https://example.com/\(id).png")!),
        description: nil,
        language: language,
        topics: topics,
        forksCount: 0,
        starCount: starCount,
        isStarred: isStarred
    )
}

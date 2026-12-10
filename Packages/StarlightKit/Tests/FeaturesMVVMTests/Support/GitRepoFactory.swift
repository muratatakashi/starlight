import Domain
import Foundation

/// テスト用にリポジトリを作る
func makeGitRepo(id: Int, starCount: Int = 0, isStarred: Bool = false) -> GitRepo {
    GitRepo(
        id: GitRepoID(id),
        fullName: "owner\(id)/repo\(id)",
        owner: GitRepoOwner(login: "owner\(id)", avatarURL: URL(string: "https://example.com/\(id).png")!),
        description: nil,
        language: nil,
        topics: [],
        forksCount: 0,
        starCount: starCount,
        isStarred: isStarred
    )
}

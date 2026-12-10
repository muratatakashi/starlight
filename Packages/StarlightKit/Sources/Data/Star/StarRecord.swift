import Foundation
import SwiftData

/// スター状態の保存 1 件分。リポジトリごとに「今スターを付けているか」を持つ（差分ではない）
@Model
final class StarRecord {
    @Attribute(.unique) var gitRepoID: Int
    var isStarred: Bool
    var updatedAt: Date

    init(gitRepoID: Int, isStarred: Bool, updatedAt: Date) {
        self.gitRepoID = gitRepoID
        self.isStarred = isStarred
        self.updatedAt = updatedAt
    }
}

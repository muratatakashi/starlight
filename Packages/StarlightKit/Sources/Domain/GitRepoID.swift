/// GitHub のリポジトリの識別子。他の `Int` と取り違えないように型で包む
nonisolated public struct GitRepoID: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let rawValue: Int

    public init(_ rawValue: Int) {
        self.rawValue = rawValue
    }

    public var description: String {
        String(self.rawValue)
    }

    public static func < (lhs: GitRepoID, rhs: GitRepoID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

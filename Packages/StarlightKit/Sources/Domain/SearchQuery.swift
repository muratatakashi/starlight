/// リポジトリの検索の条件
nonisolated public struct SearchQuery: Hashable, Sendable {
    /// 並び順
    public enum Sort: Hashable, Sendable {
        /// スターの多い順
        case stars
        /// 検索語との一致度の高い順（GitHub の既定）
        case bestMatch
    }

    /// GitHub の検索の構文で書いた検索語（例: `language:swift stars:>1000`）
    public let text: String
    public let sort: Sort

    public init(text: String, sort: Sort) {
        self.text = text
        self.sort = sort
    }

    /// 起動直後に出す既定の検索。Swift でスターが 1000 より多いものを、スターの多い順に並べる（ADR 0008）
    public static let `default` = SearchQuery(text: "language:swift stars:>1000", sort: .stars)

    /// 既定の検索かどうか。キャッシュするのは既定の検索の結果だけ
    public var isDefault: Bool {
        self == .default
    }
}

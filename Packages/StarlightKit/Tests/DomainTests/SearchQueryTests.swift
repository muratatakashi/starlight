import Testing

@testable import Domain

/// 検索の条件（検索語と並び順）を確かめる
struct SearchQueryTests {
    /// 既定の検索は「Swift でスターが 1000 より多いもの」を、スターの多い順に並べること（ADR 0008）
    @Test func defaultQuerySearchesPopularSwiftReposByStars() {
        #expect(SearchQuery.default.text == "language:swift stars:>1000")
        #expect(SearchQuery.default.sort == .stars)
    }

    /// 既定の検索かどうかを判定できること。キャッシュするのは既定の検索だけなので、その判定に使う
    @Test func identifiesDefaultQuery() {
        #expect(SearchQuery.default.isDefault)
        #expect(!SearchQuery(text: "swiftui", sort: .stars).isDefault)
        #expect(!SearchQuery(text: "language:swift stars:>1000", sort: .bestMatch).isDefault)
    }
}

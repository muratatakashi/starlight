import Domain
import Foundation
import Testing

@testable import Data

/// Repository の組み立て（UI テスト用の Repository）を確かめる
struct GitRepoRepositoryFactoryTests {
    /// UI テスト用の Repository は、ネットワークの代わりに渡した応答を返すこと。検索の条件によらず同じ応答
    @Test func uiTestRepositoryServesTheFixture() async throws {
        let repository = GitRepoRepositoryFactory.uiTest(fixture: SearchJSON.data(ids: [5, 6]))

        #expect(try await repository.search(.default) == .fresh)
        #expect(repository.gitRepos.map(\.id.rawValue) == [5, 6])
        #expect(try await repository.search(SearchQuery(text: "swiftui", sort: .bestMatch)) == .fresh)
        #expect(repository.gitRepos.map(\.id.rawValue) == [5, 6])
    }

    /// UI テスト用の Repository は、起動のたびにスターのない状態から始まること
    @Test func uiTestRepositoryStartsWithoutStarsEveryTime() async throws {
        let fixture = SearchJSON.data(ids: [1])
        let first = GitRepoRepositoryFactory.uiTest(fixture: fixture)
        _ = try await first.search(.default)
        try await first.setStarred(true, id: GitRepoID(1))

        // 起動し直すたびに、前回のスターは残らない（UI テストを毎回同じ状態から始めるため）
        let second = GitRepoRepositoryFactory.uiTest(fixture: fixture)
        _ = try await second.search(.default)

        #expect(second.gitRepo(id: GitRepoID(1))?.isStarred == false)
    }
}

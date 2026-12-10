import Testing

@testable import Domain

/// 似ているリポジトリの選定（ADR 0007）を確かめる
struct GitRepoRecommenderTests {
    private let _recommender = GitRepoRecommender()

    private func _ids(_ repos: [GitRepo]) -> [Int] {
        repos.map(\.id.rawValue)
    }

    /// 対象のリポジトリ自身は選ばないこと
    @Test func excludesTarget() {
        let target = makeGitRepo(id: 1, topics: ["ios"])
        let result = self._recommender.recommend(for: target, in: [target, makeGitRepo(id: 2)])
        #expect(self._ids(result) == [2])
    }

    /// トピックの重なり（Jaccard 係数）の大きいものが先に来ること
    @Test func ranksByTopicOverlap() {
        let target = makeGitRepo(id: 1, topics: ["ios", "swiftui", "networking"])
        let all = [
            target,
            makeGitRepo(id: 2, topics: ["ios"], starCount: 9_999),  // 1/3
            makeGitRepo(id: 3, topics: ["ios", "swiftui"]),  // 2/3
            makeGitRepo(id: 4, topics: ["linux"], starCount: 9_999),  // 0
        ]
        #expect(self._ids(self._recommender.recommend(for: target, in: all)) == [3, 2])
    }

    /// 共通の数ではなく割合で比べること。トピックをたくさん付けたリポジトリが有利にならない
    @Test func usesRatioNotSharedCount() {
        let target = makeGitRepo(id: 1, topics: ["ios", "swiftui"])
        let all = [
            target,
            // 共通 2 / 合わせて 6 = 1/3
            makeGitRepo(id: 2, topics: ["ios", "swiftui", "a", "b", "c", "d"]),
            // 共通 1 / 合わせて 2 = 1/2
            makeGitRepo(id: 3, topics: ["ios"]),
        ]
        #expect(self._ids(self._recommender.recommend(for: target, in: all)) == [3, 2])
    }

    /// 重なりが同じなら、対象と言語が同じものを先にすること
    @Test func prefersSameLanguageOnTie() {
        let target = makeGitRepo(id: 1, language: "Swift", topics: ["ios"])
        let all = [
            target,
            makeGitRepo(id: 2, language: "Kotlin", topics: ["ios"], starCount: 9_999),
            makeGitRepo(id: 3, language: "Swift", topics: ["ios"]),
        ]
        #expect(self._ids(self._recommender.recommend(for: target, in: all)) == [3, 2])
    }

    /// 言語が分からない（nil）もの同士は、同じ言語として扱わないこと
    @Test func unknownLanguagesDoNotMatch() {
        let target = makeGitRepo(id: 1, language: nil)
        let all = [
            target,
            makeGitRepo(id: 2, language: nil, starCount: 10),
            makeGitRepo(id: 3, language: "Swift", starCount: 20),
        ]
        // どちらも同じ言語ではないので、スター数で決まる
        #expect(self._ids(self._recommender.recommend(for: target, in: all)) == [3, 2])
    }

    /// 重なりと言語が同じなら、スター数の多い順、最後に id の小さい順にすること
    @Test func breaksTiesByStarsThenID() {
        let target = makeGitRepo(id: 1)
        let all = [
            target,
            makeGitRepo(id: 5, starCount: 10),
            makeGitRepo(id: 3, starCount: 10),
            makeGitRepo(id: 2, starCount: 30),
        ]
        let recommender = GitRepoRecommender(resultCount: 3)
        #expect(self._ids(recommender.recommend(for: target, in: all)) == [2, 3, 5])
    }

    /// 両方ともトピックがないときの重なりは 0 で、トピックが共通しないものと同じ扱いになること
    @Test func emptyTopicsOverlapIsZero() {
        let target = makeGitRepo(id: 1, topics: [])
        let all = [
            target,
            makeGitRepo(id: 2, topics: [], starCount: 10),
            makeGitRepo(id: 3, topics: ["ios"], starCount: 20),
        ]
        #expect(self._ids(self._recommender.recommend(for: target, in: all)) == [3, 2])
    }

    /// 候補が件数に満たないときは、あるだけ返すこと。候補がなければ空
    @Test func returnsWhatExistsWhenFewerThanCount() {
        let target = makeGitRepo(id: 1)
        #expect(self._ids(self._recommender.recommend(for: target, in: [target, makeGitRepo(id: 2)])) == [2])
        #expect(self._recommender.recommend(for: target, in: [target]).isEmpty)
    }

    /// 返す件数は引数で変えられること。既定は 2 件
    @Test func resultCountIsConfigurable() {
        let target = makeGitRepo(id: 1)
        let all = [target] + (2...6).map { makeGitRepo(id: $0) }
        #expect(self._recommender.recommend(for: target, in: all).count == 2)
        #expect(GitRepoRecommender(resultCount: 4).recommend(for: target, in: all).count == 4)
    }

    /// 入力の順を変えても、結果が同じであること（決定的）
    @Test func isIndependentOfInputOrder() {
        let target = makeGitRepo(id: 1, language: "Swift", topics: ["ios", "swiftui"])
        let others = [
            makeGitRepo(id: 2, language: "Swift", topics: ["ios"], starCount: 5),
            makeGitRepo(id: 3, language: "Kotlin", topics: ["ios"], starCount: 5),
            makeGitRepo(id: 4, language: "Swift", topics: ["ios"], starCount: 5),
            makeGitRepo(id: 5, topics: ["swiftui", "ios"], starCount: 1),
        ]
        let expected = self._ids(GitRepoRecommender(resultCount: 4).recommend(for: target, in: [target] + others))
        #expect(expected == [5, 2, 4, 3])
        for shuffled in [others.reversed(), [others[2], others[0], others[3], others[1]]] {
            let result = GitRepoRecommender(resultCount: 4).recommend(for: target, in: shuffled + [target])
            #expect(self._ids(result) == expected)
        }
    }
}

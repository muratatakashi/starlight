import Testing

@testable import Domain

/// 表示するスター数の計算（GitHub のスター数と、自分のスター状態から出す）を確かめる
struct StarCountTests {
    /// GitHub 上のスター状態と今のスター状態の 4 通りの組み合わせで、表示する数が正しいこと。
    /// `stargazers_count` は自分のスターを含む数とみなす。土台 = `stargazers_count` −（GitHub 上でスター済みなら 1）
    @Test(arguments: [
        // (serverCount, serverIsStarred, isStarred, expected)
        (10, false, false, 10),  // スターしていないリポジトリは、そのまま
        (10, false, true, 11),  // 新しくスターすると 1 増える
        (10, true, true, 10),  // GitHub 上でスター済みのまま、そのまま
        (10, true, false, 9),  // GitHub 上のスターを外すと 1 減る
    ])
    func resolvesAllCombinations(serverCount: Int, serverIsStarred: Bool, isStarred: Bool, expected: Int) {
        let count = StarCount.resolve(serverCount: serverCount, serverIsStarred: serverIsStarred, isStarred: isStarred)
        #expect(count == expected)
    }

    /// GitHub の値が矛盾していても（スター済みなのに 0 件）、スター数が負にならないこと
    @Test func neverBecomesNegative() {
        #expect(StarCount.resolve(serverCount: 0, serverIsStarred: true, isStarred: false) == 0)
        #expect(StarCount.resolve(serverCount: 0, serverIsStarred: true, isStarred: true) == 1)
    }
}

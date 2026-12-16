/// スター数の計算
nonisolated public enum StarCount {
    /// 表示するスター数を求める。
    /// GitHub の `stargazers_count` は自分のスターを含む数とみなし、
    /// 土台 = `stargazers_count` −（GitHub 上でスター済みなら 1）、表示 = 土台 +（今スター中なら 1）とする（ADR 0006）
    /// - Parameters:
    ///   - serverCount: GitHub の `stargazers_count`
    ///   - serverIsStarred: スター数を取得した時点で、自分がスターを付けていたか
    ///   - isStarred: 自分のスター操作を反映した、今のスター状態
    public static func resolve(serverCount: Int, serverIsStarred: Bool, isStarred: Bool) -> Int {
        let base = max(0, serverCount - (serverIsStarred ? 1 : 0))
        return base + (isStarred ? 1 : 0)
    }
}

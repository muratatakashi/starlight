import Domain

/// GitHub から届いたリポジトリの値。スター状態を反映する前の値で、Data の中だけで使う
struct GitRepoRecord: Equatable, Sendable {
    let id: GitRepoID
    let fullName: String
    let owner: GitRepoOwner
    let description: String?
    let language: String?
    let topics: [String]
    let forksCount: Int
    /// GitHub の `stargazers_count`。自分のスターを含む数とみなす（ADR 0006）
    let serverStarCount: Int

    /// 今のスター状態を反映して、画面に出す `GitRepo` を作る
    /// - Parameters:
    ///   - serverIsStarred: スター数を取得した時点で、自分がスターを付けていたか
    ///   - isStarred: 自分のスター操作を反映した、今のスター状態
    func makeGitRepo(serverIsStarred: Bool, isStarred: Bool) -> GitRepo {
        GitRepo(
            id: self.id,
            fullName: self.fullName,
            owner: self.owner,
            description: self.description,
            language: self.language,
            topics: self.topics,
            forksCount: self.forksCount,
            starCount: StarCount.resolve(
                serverCount: self.serverStarCount,
                serverIsStarred: serverIsStarred,
                isStarred: isStarred
            ),
            isStarred: isStarred
        )
    }
}

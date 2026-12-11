import Domain

/// スター状態の保存先。段階 1 は端末（`LocalStarStore`）、段階 2 は GitHub（`GitHubStarStore`）。
/// Repository はこのプロトコルだけを見て、どちらの保存先かを知らない（ADR 0004）
protocol StarStore: AnyObject {
    /// 読んだスター状態が、GitHub のスター数（`stargazers_count`）に含まれているか。
    /// GitHub から読んだ状態は含まれている（ADR 0006）。端末に保存した状態は含まれていない
    var isCountedInStarCount: Bool { get }

    /// `targets`（id → `owner/repo`）のスター状態を読む。読めなかったものは結果に入れない
    func loadStates(for targets: [GitRepoID: String]) async -> [GitRepoID: Bool]

    /// リポジトリのスター状態を保存する
    func save(isStarred: Bool, id: GitRepoID, fullName: String) async throws(AppError)
}

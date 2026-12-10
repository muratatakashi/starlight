import Domain

/// スター状態の保存先。テストでは差し替える
protocol StarStore: AnyObject {
    /// 保存済みのスター状態をすべて読む
    func loadAll() throws(AppError) -> [GitRepoID: Bool]

    /// リポジトリのスター状態を保存する。同じリポジトリはレコードを上書きする
    func save(isStarred: Bool, for id: GitRepoID) throws(AppError)
}

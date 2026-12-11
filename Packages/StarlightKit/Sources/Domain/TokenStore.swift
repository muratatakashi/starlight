/// 認証情報の保存先。本番は Keychain、テストでは差し替える（ADR 0005）
public protocol TokenStore: AnyObject {
    /// 保存済みの認証情報を読む。保存していなければ nil
    func load() throws(AppError) -> AuthCredential?

    /// 認証情報を保存する。保存済みのものは上書きする
    func save(_ credential: AuthCredential) throws(AppError)

    /// 認証情報を消す。保存していなくても成功する
    func delete() throws(AppError)
}

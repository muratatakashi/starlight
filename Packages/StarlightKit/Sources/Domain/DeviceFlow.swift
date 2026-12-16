import Foundation

/// Device Flow で受け取ったコード。`userCode` を見せ、`verificationURI` で入力してもらう
nonisolated public struct DeviceAuthorization: Equatable, Sendable {
    /// ポーリングで送る、端末を確かめるためのコード
    public let deviceCode: String
    /// 使う人がブラウザで入力するコード（例: `WDJB-MJHT`）
    public let userCode: String
    /// コードを入力するページ
    public let verificationURI: URL
    /// コードが切れる時刻
    public let expiresAt: Date
    /// ポーリングの最短の間隔（秒）
    public let interval: Int

    public init(deviceCode: String, userCode: String, verificationURI: URL, expiresAt: Date, interval: Int) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationURI = verificationURI
        self.expiresAt = expiresAt
        self.interval = interval
    }
}

/// トークンのポーリング 1 回の結果
nonisolated public enum DeviceTokenPollResult: Equatable, Sendable {
    /// 許可された
    case authorized(AuthCredential)
    /// まだ入力されていない。同じ間隔で続ける
    case pending
    /// 呼びすぎ。間隔を `interval` 秒に延ばして続ける
    case slowDown(interval: Int)
    /// コードが切れた。コードの取得からやり直す
    case expired
    /// 使う人が拒否した
    case denied
}

/// Device Flow の通信。本番は GitHub、テストでは差し替える（ADR 0005・0011）
public protocol DeviceFlowService {
    /// コードを取る
    func requestDeviceCode(scope: String) async throws(AppError) -> DeviceAuthorization

    /// トークンを 1 回問い合わせる
    func pollToken(deviceCode: String) async throws(AppError) -> DeviceTokenPollResult

    /// リフレッシュトークンで、新しい 1 組を取る。拒否されたら `.unauthorized`
    func refresh(refreshToken: String) async throws(AppError) -> AuthCredential
}

import Domain
import Foundation

/// ログインに使う部品。アプリの組み立てで、ここからユースケースを作る
public struct AuthComponents {
    /// ログインの状態と認証情報の Single Source of Truth
    public let repository: any AuthRepository
    /// Device Flow の通信
    public let deviceFlow: any DeviceFlowService
}

/// ログインの部品を作る入口。Data の外に見せるのはこの型だけ
public enum AuthFactory {
    /// ふだん使う組み立て。GitHub の Device Flow を使い、認証情報は Keychain に保存する（ADR 0005）
    /// - Parameters:
    ///   - clientID: OAuth アプリの client ID（公開してよい値。client secret は使わない）
    ///   - keychainService: Keychain の項目を分ける名前。アプリの bundle ID を渡す
    public static func live(clientID: String, keychainService: String) -> AuthComponents {
        let deviceFlow = DeviceFlowClient(clientID: clientID)
        let repository = LiveAuthRepository(
            tokenStore: KeychainTokenStore(service: keychainService),
            userSource: GitHubUserRemoteDataSource(),
            deviceFlow: deviceFlow
        )
        return AuthComponents(repository: repository, deviceFlow: deviceFlow)
    }

    /// UI テスト用。ネットワークにも Keychain にも出ず、ログインしていない状態から始まる。
    /// ログインのシートでは決まったコードを見せ、許可を待ち続ける
    /// - Parameter isSignedIn: true なら、ダミーの認証情報を入れてログインの状態で始める（スターの付け外しを確かめる UI テスト用）
    public static func uiTest(isSignedIn: Bool = false) -> AuthComponents {
        let deviceFlow = FixtureDeviceFlowService()
        let tokenStore = InMemoryTokenStore()
        if isSignedIn {
            // メモリ上の保存先なので失敗しない。トークンはどこにも送らない（ユーザーの取得もスターの保存先も通信しない）
            try? tokenStore.save(
                AuthCredential(
                    accessToken: "ui-test",
                    accessTokenExpiresAt: nil,
                    refreshToken: nil,
                    refreshTokenExpiresAt: nil
                )
            )
        }
        let repository = LiveAuthRepository(
            tokenStore: tokenStore,
            userSource: OfflineUserRemoteDataSource(),
            deviceFlow: deviceFlow
        )
        return AuthComponents(repository: repository, deviceFlow: deviceFlow)
    }
}

/// メモリ上だけに保存する認証情報の保存先（UI テスト用）
final class InMemoryTokenStore: TokenStore {
    private var _credential: AuthCredential?

    func load() throws(AppError) -> AuthCredential? {
        self._credential
    }

    func save(_ credential: AuthCredential) throws(AppError) {
        self._credential = credential
    }

    func delete() throws(AppError) {
        self._credential = nil
    }
}

/// 決まったコードを返し、許可を待ち続ける Device Flow（UI テスト用）
struct FixtureDeviceFlowService: DeviceFlowService {
    func requestDeviceCode(scope: String) async throws(AppError) -> DeviceAuthorization {
        DeviceAuthorization(
            deviceCode: "ui-test",
            userCode: "TEST-CODE",
            verificationURI: URL(string: "https://github.com/login/device")!,
            expiresAt: Date().addingTimeInterval(900),
            interval: 5
        )
    }

    func pollToken(deviceCode: String) async throws(AppError) -> DeviceTokenPollResult {
        .pending
    }

    func refresh(refreshToken: String) async throws(AppError) -> AuthCredential {
        throw .unauthorized
    }
}

/// いつもオフラインになるユーザーの取得元（UI テスト用）
final class OfflineUserRemoteDataSource: UserRemoteDataSource {
    func fetchUser(accessToken: String) async throws(AppError) -> GitHubUser {
        throw .offline
    }
}

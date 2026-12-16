import Data
import Domain
import FeaturesTCA
import Foundation

/// TCA 版の依存を組み立てる場所。どの実装を使うかは、ここだけで決める
///
/// MVVM 版の CompositionRoot と同じ `Data` の実装を作り、依存クライアントに包む（ADR 0013）。
/// 一覧と詳細には同じ Repository を渡す。スター状態を 1 か所で持つため（Single Source of Truth、ADR 0002）
struct CompositionRoot {
    let clients: LiveClients

    /// 起動引数 `-UITest` があれば、アプリに入れた JSON を返し、スターをメモリ上だけに保存する。
    /// ログインもネットワークと Keychain に出ず、ログインしていない状態から始める。
    /// `-UITestSignedIn` もあれば、ダミーの認証情報でログインの状態から始める。MVVM 版と同じ扱い
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> CompositionRoot {
        let repository: any GitRepoRepository
        let auth: AuthComponents
        if arguments.contains("-UITest") {
            auth = AuthFactory.uiTest(isSignedIn: arguments.contains("-UITestSignedIn"))
            repository = GitRepoRepositoryFactory.uiTest(fixture: Self._loadFixture())
        } else {
            auth = AuthFactory.live(
                clientID: Self._clientID(),
                keychainService: Bundle.main.bundleIdentifier ?? "StarlightTCA"
            )
            // スター状態の確認と付け外しに、ログインのトークンを使う
            repository = GitRepoRepositoryFactory.live(authRepository: auth.repository)
        }
        let dependencies = LiveDependencies(
            gitRepoRepository: repository,
            authRepository: auth.repository,
            signIn: LiveSignInUseCase(
                deviceFlow: auth.deviceFlow,
                authRepository: auth.repository,
                gitRepoRepository: repository
            ),
            signOut: LiveSignOutUseCase(authRepository: auth.repository, gitRepoRepository: repository),
            toggleStar: LiveToggleStarUseCase(authRepository: auth.repository, gitRepoRepository: repository)
        )
        return CompositionRoot(clients: LiveClients(dependencies: dependencies))
    }

    /// Info.plist の `GitHubClientID`（`Config/Starlight.xcconfig` の `GITHUB_CLIENT_ID`）を読む
    private static func _clientID() -> String {
        guard
            let clientID = Bundle.main.object(forInfoDictionaryKey: "GitHubClientID") as? String,
            !clientID.isEmpty
        else {
            preconditionFailure("Info.plist に GitHubClientID がありません。Config/Starlight.xcconfig を確かめてください")
        }
        return clientID
    }

    private static func _loadFixture() -> Data {
        guard
            let url = Bundle.main.url(forResource: "search", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else {
            preconditionFailure("UI テスト用の search.json がアプリに入っていません")
        }
        return data
    }
}

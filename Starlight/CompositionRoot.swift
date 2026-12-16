import Data
import Domain
import FeaturesMVVM
import Foundation
import SwiftUI

/// アプリの依存を組み立てる場所。どの実装を使うかは、ここだけで決める
///
/// 画面の Factory（`ScreenFactory`）も兼ね、画面ごとの依存を組み立てて画面を返す（ADR 0015）。
/// 一覧と詳細には同じ Repository を渡す。スター状態を 1 か所で持つため（Single Source of Truth、ADR 0002）
@MainActor
struct CompositionRoot {
    let navigation: AppNavigation
    // ここから下は、外からは画面（`ScreenFactory`）越しにだけ使う
    private let _gitRepoRepository: any GitRepoRepository
    private let _authRepository: any AuthRepository
    private let _signIn: any SignInUseCase
    private let _signOut: any SignOutUseCase
    private let _toggleStar: any ToggleStarUseCase

    private init(
        navigation: AppNavigation,
        gitRepoRepository: any GitRepoRepository,
        authRepository: any AuthRepository,
        signIn: any SignInUseCase,
        signOut: any SignOutUseCase,
        toggleStar: any ToggleStarUseCase
    ) {
        self.navigation = navigation
        self._gitRepoRepository = gitRepoRepository
        self._authRepository = authRepository
        self._signIn = signIn
        self._signOut = signOut
        self._toggleStar = toggleStar
    }

    /// 起動引数 `-UITest` があれば、アプリに入れた JSON を返し、スターをメモリ上だけに保存する。
    /// ログインもネットワークと Keychain に出ず、ログインしていない状態から始める。
    /// UI テストがネットワークや前回の状態に左右されないようにするため。
    /// `-UITestSignedIn` もあれば、ダミーの認証情報でログインの状態から始める（スターの付け外しにはログインが要るため）
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> CompositionRoot {
        let repository: any GitRepoRepository
        let auth: AuthComponents
        if arguments.contains("-UITest") {
            auth = AuthFactory.uiTest(isSignedIn: arguments.contains("-UITestSignedIn"))
            repository = GitRepoRepositoryFactory.uiTest(fixture: Self._loadFixture())
        } else {
            auth = AuthFactory.live(
                clientID: Self._clientID(),
                keychainService: Bundle.main.bundleIdentifier ?? "Starlight"
            )
            // スター状態の確認と付け外しに、ログインのトークンを使う
            repository = GitRepoRepositoryFactory.live(authRepository: auth.repository)
        }
        return CompositionRoot(
            navigation: AppNavigation(),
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

extension CompositionRoot: ScreenFactory {
    var account: AccountDependencies {
        AccountDependencies(authRepository: self._authRepository, signOut: self._signOut)
    }

    func makeList(selection: Binding<GitRepoID?>) -> GitRepoListView {
        GitRepoListView(
            dependencies: GitRepoListDependencies(gitRepoRepository: self._gitRepoRepository),
            selection: selection
        )
    }

    func makeDetail(id: GitRepoID, onSignInRequired: @escaping () -> Void) -> GitRepoDetailView {
        GitRepoDetailView(
            id: id,
            dependencies: GitRepoDetailDependencies(
                gitRepoRepository: self._gitRepoRepository,
                toggleStar: self._toggleStar
            ),
            onSignInRequired: onSignInRequired
        )
    }

    func makeSignInSheet() -> SignInSheet {
        SignInSheet(dependencies: SignInDependencies(signIn: self._signIn))
    }
}

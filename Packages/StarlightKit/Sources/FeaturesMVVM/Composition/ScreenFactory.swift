import Domain
import SwiftUI

/// 画面を作る。`RootView` が受け取る依存は、これとナビゲーションの状態だけ（ADR 0015）
///
/// 実装は App ターゲットの CompositionRoot が持ち、画面ごとの依存を組み立てて画面を返す。
/// `RootView` は「どの画面を出すか」だけを決め、画面の作り方は知らない
public protocol ScreenFactory {
    /// リポジトリ一覧の画面。選んだリポジトリの id を `selection` に入れる
    func makeList(selection: Binding<GitRepoID?>) -> GitRepoListView
    /// リポジトリ詳細の画面。スターにログインが要るときは `onSignInRequired` を呼ぶ
    func makeDetail(id: GitRepoID, onSignInRequired: @escaping () -> Void) -> GitRepoDetailView
    /// ログインのシート
    func makeSignInSheet() -> SignInSheet
    /// アカウント（ログインの状態とログアウト）の依存
    ///
    /// ログインの状態は、一覧のツールバー・ログインのシート・詳細のスターをまたいで使う。
    /// そのため画面にはせず、`RootView` がこの依存から ViewModel を作って持つ
    var account: AccountDependencies { get }
}

/// 一覧の画面が使う依存
///
/// 一覧に依存を足すときは、ここにプロパティを足し、組み立ては App ターゲットの CompositionRoot で行う
public struct GitRepoListDependencies {
    let gitRepoRepository: any GitRepoRepository

    public init(gitRepoRepository: any GitRepoRepository) {
        self.gitRepoRepository = gitRepoRepository
    }

    func makeViewModel() -> GitRepoListViewModel {
        GitRepoListViewModel(repository: self.gitRepoRepository)
    }
}

/// 詳細の画面が使う依存
///
/// 詳細に依存を足すときは、ここにプロパティを足し、組み立ては App ターゲットの CompositionRoot で行う
public struct GitRepoDetailDependencies {
    let gitRepoRepository: any GitRepoRepository
    let toggleStar: any ToggleStarUseCase

    public init(gitRepoRepository: any GitRepoRepository, toggleStar: any ToggleStarUseCase) {
        self.gitRepoRepository = gitRepoRepository
        self.toggleStar = toggleStar
    }

    func makeViewModel(id: GitRepoID) -> GitRepoDetailViewModel {
        GitRepoDetailViewModel(id: id, repository: self.gitRepoRepository, toggleStar: self.toggleStar)
    }
}

/// ログインのシートが使う依存
public struct SignInDependencies {
    let signIn: any SignInUseCase

    public init(signIn: any SignInUseCase) {
        self.signIn = signIn
    }

    func makeViewModel() -> SignInViewModel {
        SignInViewModel(signIn: self.signIn)
    }
}

/// アカウント（ログインの状態とログアウト）が使う依存
public struct AccountDependencies {
    let authRepository: any AuthRepository
    let signOut: any SignOutUseCase

    public init(authRepository: any AuthRepository, signOut: any SignOutUseCase) {
        self.authRepository = authRepository
        self.signOut = signOut
    }

    func makeViewModel() -> AccountViewModel {
        AccountViewModel(authRepository: self.authRepository, signOut: self.signOut)
    }
}

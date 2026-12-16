import Domain
import SwiftUI

/// アプリのルート画面。サイドバーに一覧、詳細カラムに選んだリポジトリの詳細を出す
///
/// - iPhone（compact）では畳まれて、一覧 → 詳細 → 似ているリポジトリの詳細と画面を積む
/// - iPad では一覧と詳細が並ぶ。詳細カラムは `NavigationStack` で、似ているリポジトリをその中に積む
public struct RootView: View {
    private let _factory: any ScreenFactory
    @Bindable private var _navigation: AppNavigation
    /// ログインの状態。一覧のツールバー・ログインのシート・詳細のスターをまたいで使うので、ルート画面が持つ
    @State private var _accountViewModel: AccountViewModel

    /// - Parameters:
    ///   - factory: 一覧・詳細・ログインのシートを作る。依存はここからだけ受け取る（ADR 0015）
    ///   - navigation: 選んだリポジトリと、詳細カラムに積んだリポジトリ
    public init(factory: any ScreenFactory, navigation: AppNavigation) {
        self._factory = factory
        self.__navigation = Bindable(navigation)
        self.__accountViewModel = State(initialValue: factory.account.makeViewModel())
    }

    public var body: some View {
        NavigationSplitView {
            self._factory.makeList(selection: self.$_navigation.selectedID)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        AccountButton(viewModel: self._accountViewModel)
                    }
                }
        } detail: {
            NavigationStack(path: self.$_navigation.detailPath) {
                self._detailRoot
                    .navigationDestination(for: GitRepoID.self) { id in
                        self._detail(id: id)
                    }
            }
        }
        .task {
            await self._accountViewModel.restore()
        }
        .sheet(isPresented: self.$_accountViewModel.isPresentingSignIn) {
            self._factory.makeSignInSheet()
        }
        .alert(
            Text("account.signOutFailed.title", bundle: .module),
            isPresented: self.$_accountViewModel.isShowingSignOutError
        ) {
            Button {
            } label: {
                Text("common.ok", bundle: .module)
            }
        } message: {
            Text("account.signOutFailed.message", bundle: .module)
        }
    }

    /// 詳細画面。ViewModel は画面ごとに作る（似ているリポジトリへ進むと、別の ViewModel の詳細を積む）
    private func _detail(id: GitRepoID) -> some View {
        self._factory.makeDetail(id: id) {
            self._accountViewModel.signIn()
        }
    }

    @ViewBuilder private var _detailRoot: some View {
        if let id = self._navigation.selectedID {
            self._detail(id: id)
                // 選んだリポジトリが変わったら、詳細を作り直す
                .id(id)
        } else {
            ContentUnavailableView {
                Label {
                    Text("detail.noSelection", bundle: .module)
                } icon: {
                    Image(systemName: "book.closed")
                }
            }
        }
    }
}

#if DEBUG
    #Preview {
        RootView(factory: PreviewScreenFactory(), navigation: AppNavigation())
    }
#endif

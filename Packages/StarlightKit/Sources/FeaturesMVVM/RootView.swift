import Domain
import SwiftUI

/// アプリのルート画面。サイドバーに一覧、詳細カラムに選んだリポジトリの詳細を出す
///
/// - iPhone（compact）では畳まれて、一覧 → 詳細 → 似ているリポジトリの詳細と画面を積む
/// - iPad では一覧と詳細が並ぶ。詳細カラムは `NavigationStack` で、似ているリポジトリをその中に積む
public struct RootView: View {
    private let _repository: any GitRepoRepository
    @Bindable private var _navigation: AppNavigation
    @State private var _listViewModel: GitRepoListViewModel

    public init(repository: any GitRepoRepository, navigation: AppNavigation) {
        self._repository = repository
        self.__navigation = Bindable(navigation)
        self.__listViewModel = State(initialValue: GitRepoListViewModel(repository: repository))
    }

    public var body: some View {
        NavigationSplitView {
            GitRepoListView(viewModel: self._listViewModel, selection: self.$_navigation.selectedID)
        } detail: {
            NavigationStack(path: self.$_navigation.detailPath) {
                self._detailRoot
                    .navigationDestination(for: GitRepoID.self) { id in
                        self._detail(id: id)
                    }
            }
        }
    }

    /// 詳細画面。ViewModel は画面ごとに作る（似ているリポジトリへ進むと、別の ViewModel の詳細を積む）
    private func _detail(id: GitRepoID) -> some View {
        GitRepoDetailView(viewModel: GitRepoDetailViewModel(id: id, repository: self._repository))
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
        RootView(repository: PreviewGitRepoRepository(), navigation: AppNavigation())
    }
#endif

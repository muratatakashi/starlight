import DesignSystem
import Domain
import SwiftUI

/// リポジトリ一覧の画面。API が返した順のまま表示し、選んだリポジトリの id を `selection` に入れる
struct GitRepoListView: View {
    @Bindable private var _viewModel: GitRepoListViewModel
    @Binding private var _selection: GitRepoID?

    init(viewModel: GitRepoListViewModel, selection: Binding<GitRepoID?>) {
        self.__viewModel = Bindable(viewModel)
        self.__selection = selection
    }

    var body: some View {
        self._content
            .navigationTitle(Text("list.title", bundle: .module))
            .searchable(text: self.$_viewModel.searchText, prompt: Text("list.search.prompt", bundle: .module))
            // 検索語はコードの名前が多いので、自動の修正と大文字化をしない
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .task {
                await self._viewModel.load()
            }
    }

    @ViewBuilder private var _content: some View {
        switch self._viewModel.phase {
        case .loading:
            self._skeleton
        case .loaded where self._viewModel.gitRepos.isEmpty:
            self._empty
        case .loaded:
            self._list
        case .failed(let error):
            self._failure(error)
        }
    }

    private var _list: some View {
        List(selection: self.$_selection) {
            Section {
                ForEach(self._viewModel.gitRepos) { gitRepo in
                    GitRepoRow(
                        fullName: gitRepo.fullName,
                        avatarURL: gitRepo.owner.avatarURL,
                        starCount: gitRepo.starCount,
                        isStarred: gitRepo.isStarred
                    )
                    .equatable()
                    // UI テストで行を見つけるための識別子
                    .accessibilityIdentifier("gitRepoRow.\(gitRepo.id)")
                    .tag(gitRepo.id)
                }
            } header: {
                // plain の List ではセクションの見出しが上に張り付くので、スクロールしてもバナーが見える
                if let error = self._viewModel.bannerError {
                    StatusBanner(error: error) {
                        await self._viewModel.refresh()
                    }
                    .listRowInsets(EdgeInsets())
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await self._viewModel.refresh()
        }
    }

    /// 読み込み中は、行の形だけをぼかして出す
    private var _skeleton: some View {
        List(0..<8, id: \.self) { _ in
            GitRepoRow(fullName: "owner/repository-name", avatarURL: nil, starCount: 1_000, isStarred: false)
        }
        .listStyle(.plain)
        .redacted(reason: .placeholder)
        .disabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("list.loading", bundle: .module))
    }

    @ViewBuilder private var _empty: some View {
        let text = self._viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("list.empty.title", bundle: .module)
                } icon: {
                    Image(systemName: "tray")
                }
            } actions: {
                self._retryButton {
                    await self._viewModel.refresh()
                }
            }
        } else {
            ContentUnavailableView.search(text: text)
        }
    }

    private func _failure(_ error: AppError) -> some View {
        ContentUnavailableView {
            Label {
                Text("list.failed.title", bundle: .module)
            } icon: {
                Image(systemName: error.bannerSystemImage)
            }
        } description: {
            Text(error.message)
        } actions: {
            self._retryButton {
                await self._viewModel.load()
            }
        }
    }

    private func _retryButton(action: @escaping () async -> Void) -> some View {
        Button {
            Task {
                await action()
            }
        } label: {
            Text("common.retry", bundle: .module)
        }
        .buttonStyle(.borderedProminent)
    }
}

#if DEBUG
    private struct _ListPreview: View {
        @State private var _viewModel: GitRepoListViewModel
        @State private var _selection: GitRepoID?

        init(_ scenario: PreviewGitRepoRepository.Scenario) {
            self.__viewModel = State(
                initialValue: GitRepoListViewModel(repository: PreviewGitRepoRepository(scenario: scenario))
            )
        }

        var body: some View {
            NavigationStack {
                GitRepoListView(viewModel: self._viewModel, selection: self.$_selection)
            }
        }
    }

    #Preview("表示") { _ListPreview(.fresh) }
    #Preview("読み込み中") { _ListPreview(.loadingForever) }
    #Preview("0 件") { _ListPreview(.empty) }
    #Preview("オフライン表示中") { _ListPreview(.cached(reason: .offline)) }
    #Preview("レート制限") { _ListPreview(.cached(reason: .rateLimited(resetAt: .now.addingTimeInterval(600)))) }
    #Preview("エラー") { _ListPreview(.failed(.network)) }
#endif

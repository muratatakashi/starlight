import ComposableArchitecture
import DesignSystem
import Domain
import SwiftUI

/// リポジトリ一覧の画面（TCA 版）。API が返した順のまま表示し、選んだリポジトリの id を `selection` に入れる
///
/// 画面に出す値はすべて `GitRepoListFeature.State` から読む
public struct GitRepoListView: View {
    @Bindable private var _store: StoreOf<GitRepoListFeature>
    @Binding private var _selection: GitRepoID?

    /// - Parameters:
    ///   - store: 一覧の Store
    ///   - selection: 選んだリポジトリの id
    public init(store: StoreOf<GitRepoListFeature>, selection: Binding<GitRepoID?>) {
        self.__store = Bindable(store)
        self.__selection = selection
    }

    public var body: some View {
        self._content
            .navigationTitle(Text("list.title", bundle: .module))
            .searchable(text: self.$_store.searchText, prompt: Text("list.search.prompt", bundle: .module))
            // 検索語はコードの名前が多いので、自動の修正と大文字化をしない
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .task {
                await self._store.send(.task).finish()
            }
    }

    @ViewBuilder private var _content: some View {
        switch self._store.phase {
        case .loading:
            self._skeleton
        case .loaded where self._store.gitRepos.isEmpty:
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
                ForEach(self._store.gitRepos) { gitRepo in
                    GitRepoRow(
                        fullName: gitRepo.fullName,
                        avatarURL: gitRepo.owner.avatarURL,
                        starCount: gitRepo.starCount,
                        isStarred: gitRepo.isStarred
                    )
                    .equatable()
                    // UI テストで行を見つけるための識別子（MVVM 版とそろえる）
                    .accessibilityIdentifier("gitRepoRow.\(gitRepo.id)")
                    .tag(gitRepo.id)
                }
            } header: {
                // plain の List ではセクションの見出しが上に張り付くので、スクロールしてもバナーが見える
                if let error = self._store.bannerError {
                    StatusBanner(error: error) {
                        await self._store.send(.refreshRequested).finish()
                    }
                    .listRowInsets(EdgeInsets())
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await self._store.send(.refreshRequested).finish()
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
        let text = self._store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("list.empty.title", bundle: .module)
                } icon: {
                    Image(systemName: "tray")
                }
            } actions: {
                self._retryButton(.refreshRequested)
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
            self._retryButton(.retryButtonTapped)
        }
    }

    private func _retryButton(_ action: GitRepoListFeature.Action) -> some View {
        Button {
            self._store.send(action)
        } label: {
            Text("common.retry", bundle: .module)
        }
        .buttonStyle(.borderedProminent)
    }
}

#if DEBUG
    private struct _ListPreview: View {
        @State private var _store: StoreOf<GitRepoListFeature>
        @State private var _selection: GitRepoID?

        /// - Parameters:
        ///   - search: 検索の結果
        ///   - gitRepos: 購読から流すリポジトリ
        init(
            search: @escaping @Sendable (SearchQuery) async throws(AppError) -> SearchOutcome = { _ in .fresh },
            gitRepos: [GitRepo]? = nil
        ) {
            self.__store = State(
                initialValue: Store(initialState: GitRepoListFeature.State()) {
                    GitRepoListFeature()
                } withDependencies: {
                    $0.gitRepoClient.search = search
                    if let gitRepos {
                        $0.gitRepoClient.gitRepos = { AsyncStream { $0.yield(gitRepos) } }
                    }
                }
            )
        }

        var body: some View {
            NavigationStack {
                GitRepoListView(store: self._store, selection: self.$_selection)
            }
        }
    }

    #Preview("表示") { _ListPreview() }
    #Preview("読み込み中") {
        _ListPreview { _ in
            try? await Task.never()
            return .fresh
        }
    }
    #Preview("0 件") { _ListPreview(gitRepos: []) }
    #Preview("オフライン表示中") { _ListPreview { _ in .cached(reason: .offline) } }
    #Preview("レート制限") {
        _ListPreview { _ in .cached(reason: .rateLimited(resetAt: .now.addingTimeInterval(600))) }
    }
    #Preview("エラー") { _ListPreview(search: { _ throws(AppError) in throw .network }, gitRepos: []) }
#endif

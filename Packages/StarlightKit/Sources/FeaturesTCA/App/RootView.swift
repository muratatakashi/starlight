import ComposableArchitecture
import Domain
import SwiftUI

/// TCA 版のルート画面。サイドバーに一覧、詳細カラムに選んだリポジトリの詳細を出す
///
/// - iPhone（compact）では畳まれて、一覧 → 詳細 → 積んだ詳細と画面を積む
/// - iPad では一覧と詳細が並ぶ。詳細カラムは `NavigationStack` で、積んだ詳細をその中に出す
///
/// Store はこの画面が自分の `@State` で作って持つ。依存は `@Dependency` が解決するので、App は何も渡さない。
/// 本物の依存は App ターゲットが `liveValue` として定義する（ADR 0017）
public struct RootView: View {
    @State private var _store = Store(initialState: AppFeature.State()) {
        AppFeature()
    }

    public init() {}

    public var body: some View {
        NavigationSplitView {
            GitRepoListView(
                store: self._store.scope(state: \.list, action: \.list),
                selection: self.$_store.selectedID.sending(\.gitRepoSelected)
            )
        } detail: {
            NavigationStack(path: self.$_store.scope(state: \.path, action: \.path)) {
                self._detailRoot
            } destination: { store in
                GitRepoDetailView(store: store)
            }
        }
        .task {
            self._store.send(.launched)
        }
    }

    @ViewBuilder private var _detailRoot: some View {
        if let store = self._store.scope(state: \.detail, action: \.detail) {
            GitRepoDetailView(store: store)
                // 選んだリポジトリが変わったら、詳細を作り直す
                .id(store.state.id)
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
        RootView()
    }
#endif

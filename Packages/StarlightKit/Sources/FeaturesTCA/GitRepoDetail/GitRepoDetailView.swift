import ComposableArchitecture
import SwiftUI

/// リポジトリ詳細の画面（TCA 版）
///
/// 今は選んだリポジトリの id を出すだけの仮のもの。中身は PR 17 で作る
struct GitRepoDetailView: View {
    let store: StoreOf<GitRepoDetailFeature>

    var body: some View {
        // 仮の画面なので、文言はカタログに入れない（PR 17 で差し替える）
        Text(verbatim: "GitRepo \(self.store.state.id)")
            .font(.title2)
            .accessibilityIdentifier("tca.detailPlaceholder")
    }
}

import SwiftUI

/// アプリのルート画面。一覧と詳細の実装までは仮の表示にしておく
public struct RootView: View {
    public init() {}

    public var body: some View {
        NavigationStack {
            Text("準備中")
                .navigationTitle("リポジトリ")
        }
    }
}

#Preview {
    RootView()
}

import SwiftUI

/// 最新の結果を出せていないときに、一覧の上に出すバナー。理由とリトライボタンを出す
///
/// リトライ中はボタンをくるくる回る表示に替えて押せなくする。通信が遅いと、押したかどうか分からなくなるため。
/// `Domain` に依存しないよう、エラーではなくアイコン・見出し・本文を受け取る。エラーから文言を選ぶのは画面の層（ADR 0014）
public struct StatusBanner: View {
    private let _systemImage: String
    private let _title: Text
    private let _message: Text
    private let _onRetry: () async -> Void

    @State private var _isRetrying = false

    /// - Parameters:
    ///   - systemImage: 先頭に出すアイコン（SF Symbols の名前）
    ///   - title: 見出し
    ///   - message: 本文
    ///   - onRetry: リトライボタンを押したときの処理。終わるまでボタンはリトライ中の表示になる
    public init(systemImage: String, title: Text, message: Text, onRetry: @escaping () async -> Void) {
        self._systemImage = systemImage
        self._title = title
        self._message = message
        self._onRetry = onRetry
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: self._systemImage)
                .foregroundStyle(Color.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                // List のセクション見出しに置くと前景が .secondary になり、.primary を指定しても薄くなる。
                // 具体的な色（Color.primary / Color.secondary）を指定する
                self._title
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                self._message
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button {
                guard !self._isRetrying else {
                    return
                }
                self._isRetrying = true
                Task {
                    await self._onRetry()
                    self._isRetrying = false
                }
            } label: {
                // 文字を残したまま見えなくして、リトライ中もボタンの幅を変えない
                Text("common.retry", bundle: .module)
                    .opacity(self._isRetrying ? 0 : 1)
                    .overlay {
                        if self._isRetrying {
                            ProgressView()
                        }
                    }
            }
            .buttonStyle(.bordered)
            // .disabled はボタン全体を薄くし、くるくる回る表示も見えにくくなるので使わない。
            // 2 回目のタップはアクションの中で止め、読み上げでリトライ中だと伝える
            .accessibilityLabel(
                self._isRetrying
                    ? Text("banner.retrying", bundle: .module)
                    : Text("common.retry", bundle: .module)
            )
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

#Preview {
    VStack(spacing: 0) {
        StatusBanner(
            systemImage: "wifi.slash",
            title: Text(verbatim: "見出し"),
            message: Text(verbatim: "本文。リトライすると 2 秒間リトライ中の表示になる")
        ) {
            try? await Task.sleep(for: .seconds(2))
        }
        StatusBanner(
            systemImage: "exclamationmark.triangle",
            title: Text(verbatim: "長い見出しが折り返したときの見た目を確かめるための見出し"),
            message: Text(verbatim: "長い本文が折り返したときの見た目を確かめるための本文。2 行以上になる")
        ) {}
        Spacer()
    }
}

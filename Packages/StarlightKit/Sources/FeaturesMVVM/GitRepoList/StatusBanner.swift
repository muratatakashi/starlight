import Domain
import SwiftUI

/// 最新の結果を出せていないときに、一覧の上に出すバナー。理由とリトライボタンを出す
///
/// リトライ中はボタンをくるくる回る表示に替えて押せなくする。通信が遅いと、押したかどうか分からなくなるため
struct StatusBanner: View {
    private let _error: AppError
    private let _onRetry: () async -> Void

    @State private var _isRetrying = false

    init(error: AppError, onRetry: @escaping () async -> Void) {
        self._error = error
        self._onRetry = onRetry
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: self._error.bannerSystemImage)
                .foregroundStyle(Color.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                // List のセクション見出しに置くと前景が .secondary になり、.primary を指定しても薄くなる。
                // 具体的な色（Color.primary / Color.secondary）を指定する
                Text(self._error.bannerTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(self._error.message)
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
        StatusBanner(error: .offline) {
            try? await Task.sleep(for: .seconds(2))
        }
        StatusBanner(error: .rateLimited(resetAt: .now.addingTimeInterval(600))) {}
        StatusBanner(error: .network) {}
        Spacer()
    }
}

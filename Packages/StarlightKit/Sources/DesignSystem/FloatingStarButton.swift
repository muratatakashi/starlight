import SwiftUI

/// 詳細画面の右下に浮かべる、円形のスターボタン
///
/// - 押すとアイコンが弾む（`symbolEffect(.bounce)`）
/// - スター中は `Color.starActive` を敷いたガラスに、白い塗りのアイコンを出す
/// - VoiceOver ではラベル「スター」、値「オン / オフ」のトグルとして読む
///
/// ハプティクスは保存が成功したときだけ鳴らしたいので、呼び出し側で付ける
public struct FloatingStarButton: View {
    private let _isStarred: Bool
    private let _action: () -> Void

    /// ボタンの直径。Dynamic Type に合わせて大きくする
    @ScaledMetric(relativeTo: .title2) private var _diameter: CGFloat = 56

    public init(isStarred: Bool, action: @escaping () -> Void) {
        self._isStarred = isStarred
        self._action = action
    }

    public var body: some View {
        Button(action: self._action) {
            Image(systemName: self._isStarred ? "star.fill" : "star")
                .font(.title2.weight(.semibold))
                .foregroundStyle(self._isStarred ? Color.white : Color.primary)
                .symbolEffect(.bounce, value: self._isStarred)
                .frame(width: self._diameter, height: self._diameter)
                .glassEffect(.regular.tint(self._isStarred ? Color.starActive : nil).interactive(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("star.button.label", bundle: .module))
        .accessibilityValue(Text(self._isStarred ? "star.button.value.on" : "star.button.value.off", bundle: .module))
        .accessibilityAddTraits(.isToggle)
    }
}

#Preview("タップで切り替え") {
    @Previewable @State var isStarred = false
    ZStack(alignment: .bottomTrailing) {
        Color(.systemBackground)
        FloatingStarButton(isStarred: isStarred) {
            isStarred.toggle()
        }
        .padding()
    }
}

#Preview("ダークモード") {
    HStack(spacing: 24) {
        FloatingStarButton(isStarred: false) {}
        FloatingStarButton(isStarred: true) {}
    }
    .padding()
    .preferredColorScheme(.dark)
}

import SwiftUI

/// スターのアイコンとスター数。一覧の行と詳細画面で共通に使う
///
/// スター中はアイコンを塗りにして `Color.starActive` で表示する。
/// 読み上げはラベル「スター N 件」、スター中なら値「スター済み」
public struct StarBadge: View {
    private let _count: Int
    private let _isStarred: Bool

    public init(count: Int, isStarred: Bool) {
        self._count = count
        self._isStarred = isStarred
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: self._isStarred ? "star.fill" : "star")
            Text(verbatim: self._formattedCount)
                .monospacedDigit()
        }
        .font(.subheadline)
        .foregroundStyle(self._isStarred ? Color.starActive : Color.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("star.badge.accessibilityLabel \(self._formattedCount)", bundle: .module))
        .accessibilityValue(self._isStarred ? Text("star.badge.starred", bundle: .module) : Text(verbatim: ""))
    }

    /// 桁区切りした件数（例: 12,345）
    private var _formattedCount: String {
        self._count.formatted()
    }
}

#Preview("スター前・スター中") {
    VStack(alignment: .leading, spacing: 12) {
        StarBadge(count: 24, isStarred: false)
        StarBadge(count: 25, isStarred: true)
        StarBadge(count: 12_345, isStarred: true)
    }
    .padding()
}

#Preview("ダークモード") {
    VStack(alignment: .leading, spacing: 12) {
        StarBadge(count: 24, isStarred: false)
        StarBadge(count: 25, isStarred: true)
    }
    .padding()
    .preferredColorScheme(.dark)
}

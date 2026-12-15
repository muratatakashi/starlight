import SwiftUI

/// 一覧の 1 行。オーナーのアバター・リポジトリ名・スター数を出す（スターは表示だけ）
///
/// `GitRepo` を丸ごと受け取らず、表示に必要な値だけを受け取って `Equatable` にする。
/// 呼び出し側で `.equatable()` を付けると、値が変わった行だけが描き直される
public struct GitRepoRow: View, Equatable {
    private let _fullName: String
    private let _avatarURL: URL?
    private let _starCount: Int
    private let _isStarred: Bool

    /// アバターの直径。Dynamic Type に合わせて大きくする
    @ScaledMetric(relativeTo: .headline) private var _avatarDiameter: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var _dynamicTypeSize

    public init(fullName: String, avatarURL: URL?, starCount: Int, isStarred: Bool) {
        self._fullName = fullName
        self._avatarURL = avatarURL
        self._starCount = starCount
        self._isStarred = isStarred
    }

    public static func == (lhs: GitRepoRow, rhs: GitRepoRow) -> Bool {
        lhs._fullName == rhs._fullName
            && lhs._avatarURL == rhs._avatarURL
            && lhs._starCount == rhs._starCount
            && lhs._isStarred == rhs._isStarred
    }

    public var body: some View {
        // アクセシビリティサイズの文字では、アバターを上・文字を下の縦並びにして、名前の幅を確保する
        let layout =
            self._dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            RemoteImage(
                url: self._avatarURL,
                targetSize: CGSize(width: self._avatarDiameter, height: self._avatarDiameter)
            )
            .frame(width: self._avatarDiameter, height: self._avatarDiameter)
            .clipShape(.circle)
            // リポジトリ名を読み上げるので、アバターそのものは読み上げない
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(self._fullName)
                    .font(.headline)
                StarBadge(count: self._starCount, isStarred: self._isStarred)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        // 「owner/repo、スター 24 件、スター済み」のように 1 つにまとめて読む
        .accessibilityElement(children: .combine)
    }
}

#Preview("スター前・スター中") {
    List {
        GitRepoRow(
            fullName: "example/parser",
            avatarURL: URL(string: "https://picsum.photos/seed/1/200/200"),
            starCount: 24,
            isStarred: false
        )
        GitRepoRow(
            fullName: "example/very-long-repository-name-for-layout",
            avatarURL: URL(string: "https://picsum.photos/seed/2/200/200"),
            starCount: 12_345,
            isStarred: true
        )
    }
    .listStyle(.plain)
}

#Preview("アクセシビリティサイズ") {
    List {
        GitRepoRow(
            fullName: "example/parser",
            avatarURL: URL(string: "https://picsum.photos/seed/1/200/200"),
            starCount: 24,
            isStarred: true
        )
    }
    .listStyle(.plain)
    .dynamicTypeSize(.accessibility2)
}

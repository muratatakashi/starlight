import SwiftUI

extension Color {
    /// スター中の色（黄色系）
    ///
    /// ライトは白とグループ背景（`systemGroupedBackground`）の上で、ダークは黒の上で、文字のコントラスト比 4.5:1 以上になる値にしてある。
    /// どちらのモードでも、この色の上に白いアイコンを置いて 3:1 以上になる
    public static let starActive = Color("StarActive", bundle: .module)
}

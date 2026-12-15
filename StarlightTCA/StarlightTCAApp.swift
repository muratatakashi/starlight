import SwiftUI

/// TCA 版のアプリ（設計書 §12）
///
/// 今は仮の画面を出すだけ。依存の組み立て（CompositionRoot）と画面は Step 51・54 で足す
@main
struct StarlightTCAApp: App {
    var body: some Scene {
        WindowGroup {
            Text(verbatim: "Starlight TCA")
        }
    }
}

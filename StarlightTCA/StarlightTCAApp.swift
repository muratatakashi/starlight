import FeaturesTCA
import SwiftUI

/// TCA 版のアプリ（設計書 §12）
///
/// 依存は、`LiveClients.swift` の `liveValue` を `@Dependency` が解決する（ADR 0017）。ここでは画面を出すだけ
@main
struct StarlightTCAApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

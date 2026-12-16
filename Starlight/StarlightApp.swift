import FeaturesMVVM
import SwiftUI

@main
struct StarlightApp: App {
    @State private var _root = CompositionRoot.make()

    var body: some Scene {
        WindowGroup {
            RootView(factory: self._root, navigation: self._root.navigation)
        }
    }
}

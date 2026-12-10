import FeaturesMVVM
import SwiftUI

@main
struct StarlightApp: App {
    @State private var _root = CompositionRoot.make()

    var body: some Scene {
        WindowGroup {
            RootView(repository: self._root.repository, navigation: self._root.navigation)
        }
    }
}

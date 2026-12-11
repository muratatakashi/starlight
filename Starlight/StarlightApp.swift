import FeaturesMVVM
import SwiftUI

@main
struct StarlightApp: App {
    @State private var _root = CompositionRoot.make()

    var body: some Scene {
        WindowGroup {
            RootView(
                repository: self._root.repository,
                navigation: self._root.navigation,
                authRepository: self._root.authRepository,
                signIn: self._root.signIn,
                signOut: self._root.signOut,
                toggleStar: self._root.toggleStar
            )
        }
    }
}

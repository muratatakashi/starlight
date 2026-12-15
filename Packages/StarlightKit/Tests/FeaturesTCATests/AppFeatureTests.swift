import ComposableArchitecture
import Testing

@testable import FeaturesTCA

/// アプリ全体の Reducer（起動の扱い）を確かめる
@Suite struct AppFeatureTests {
    /// 起動の Action で、起動済みの状態になること
    @Test func launchedMarksAppAsLaunched() async {
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        }

        await store.send(.launched) {
            $0.hasLaunched = true
        }
    }
}

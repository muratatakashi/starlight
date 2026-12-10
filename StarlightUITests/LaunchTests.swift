import XCTest

/// アプリを起動してルート画面が出ることを確かめる仮の UI テスト。
/// 「詳細でスター → 一覧に反映」の UI テストを足すときに置き換える
final class LaunchTests: XCTestCase {
    /// 起動すると、ナビゲーションバーに「リポジトリ」が出ること
    @MainActor
    func testLaunchShowsRootView() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.navigationBars["リポジトリ"].waitForExistence(timeout: 10))
    }
}

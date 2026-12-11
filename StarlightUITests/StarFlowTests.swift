import XCTest

/// 詳細でスターすると、一覧に戻ったときにスター数と状態（色）が変わっていることを確かめる。
/// 色は画像では比べにくいので、色と同じ条件で付くアクセシビリティの値「スター済み」で確かめる
final class StarFlowTests: XCTestCase {
    override func setUp() {
        self.continueAfterFailure = false
    }

    /// 一覧の「example-2/beta-ui」（スター 4,300 件、スターなし）を開いてスターし、一覧に戻ると 4,301 件・スター済みになること
    @MainActor
    func testStarInDetailIsReflectedInList() {
        let app = XCUIApplication()
        // 実際の API には出ず、アプリに入れた JSON を使う。スターの付け外しにはログインが要るので、ログインの状態で始める
        app.launchArguments = ["-UITest", "-UITestSignedIn"]
        app.launch()

        // アプリに入れた JSON の id 1002「example-2/beta-ui」は stargazers_count 4300。スターの保存先は空
        let row = app.descendants(matching: .any)["gitRepoRow.1002"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(row.label, "example-2/beta-ui, スター 4,300 件")
        XCTAssertEqual(self._value(of: row), "")

        row.tap()

        // スターのボタンは VoiceOver でトグルとして読むので、スイッチとして見つかる
        let starButton = app.switches["detail.starButton"]
        XCTAssertTrue(starButton.waitForExistence(timeout: 5))
        XCTAssertEqual(self._value(of: starButton), "オフ")

        starButton.tap()

        XCTAssertEqual(self._value(of: starButton), "オン")

        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "example-2/beta-ui, スター 4,301 件")
        XCTAssertEqual(self._value(of: row), "スター済み")
    }

    @MainActor
    private func _value(of element: XCUIElement) -> String {
        (element.value as? String) ?? ""
    }
}

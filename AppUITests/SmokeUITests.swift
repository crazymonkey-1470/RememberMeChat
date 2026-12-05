import XCTest

/// Section 13 UI smoke tests. Each starts from a reset, in-memory state.
final class SmokeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCMotion", "NO"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    // 1
    @MainActor
    func testResetShowsFirstRun() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["What do your AIs know about you?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["addFirstAI"].exists)
    }

    // 2 and 3
    @MainActor
    func testSamplePersonAndClaudeFilter() {
        let app = launch()
        let sample = app.buttons["trySample"]
        XCTAssertTrue(sample.waitForExistence(timeout: 10))
        sample.tap()
        XCTAssertTrue(app.staticTexts["13 facts from 3 AIs · 4 known by more than one"].waitForExistence(timeout: 5))
        app.buttons["chip-Claude"].tap()
        XCTAssertTrue(app.staticTexts["Claude knows 6 of 13 facts"].waitForExistence(timeout: 5))
    }

    // 4
    @MainActor
    func testGradeSwipesAndUndo() {
        let app = launch(["-RMCSample", "YES"])
        app.tabBars.buttons["Grade"].tap()
        let card = app.descendants(matching: .any)["gradeCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("1 of 13"), card.label)
        card.swipeRight()
        XCTAssertTrue(text(app, containing: "2 of 13").waitForExistence(timeout: 5))
        app.descendants(matching: .any)["gradeCard"].swipeLeft()
        XCTAssertTrue(text(app, containing: "3 of 13").waitForExistence(timeout: 5))
        app.buttons["gradeUndo"].tap()
        XCTAssertTrue(text(app, containing: "2 of 13").waitForExistence(timeout: 5))
    }

    // 5
    @MainActor
    func testPrivacyRequestReachesPreview() {
        let app = launch(["-RMCSample", "YES"])
        app.tabBars.buttons["Privacy"].tap()
        let chatgpt = app.buttons["service-chatgpt"]
        XCTAssertTrue(chatgpt.waitForExistence(timeout: 5))
        chatgpt.tap()
        let start = app.buttons["Start a request"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let preview = app.buttons["previewRequest"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        XCTAssertTrue(text(app, containing: "dsar@openai.com").waitForExistence(timeout: 5))
    }

    // 6
    @MainActor
    func testYourDataSaysNoInternetCode() {
        let app = launch(["-RMCSample", "YES"])
        let button = app.buttons["yourDataButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(text(app, containing: "RememberMe has no internet code").waitForExistence(timeout: 5))
    }
}

import XCTest

final class SmokeUITests: XCTestCase {
    @MainActor
    func testLaunchShowsWordmark() {
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCMotion", "NO"]
        app.launch()
        XCTAssertTrue(app.staticTexts["RememberMeChat"].waitForExistence(timeout: 10))
    }
}

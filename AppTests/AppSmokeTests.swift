import XCTest
@testable import RememberMeChat

final class AppSmokeTests: XCTestCase {
    func testHostAppLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }
}

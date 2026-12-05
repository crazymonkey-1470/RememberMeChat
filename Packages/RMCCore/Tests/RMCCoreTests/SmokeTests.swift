import XCTest
@testable import RMCCore

final class SmokeTests: XCTestCase {
    func testFormatVersion() {
        XCTAssertEqual(RMCCore.formatVersion, "0.1")
    }
}

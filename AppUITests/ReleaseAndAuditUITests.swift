import XCTest

/// Phase 2, P3: in a Release build, launch arguments do nothing. CI runs this class alone, in Release,
/// on a simulator the app was just uninstalled from.
final class ReleaseBehaviorTests: XCTestCase {
    @MainActor
    func testLaunchArgumentsAreIgnored() throws {
        #if DEBUG
        throw XCTSkip("Release only")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCSample", "YES", "-RMCScreen", "map"]
        app.launch()
        XCTAssertTrue(app.buttons["Add your first AI"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["clearSample"].exists)
        XCTAssertFalse(app.staticTexts["Sample person"].exists)
        #endif
    }
}

/// Phase 2, P3: Xcode's accessibility audit on the main screens. Every issue on a screen is listed in one
/// failure message, so one CI run shows them all. Exclusions are filtered in `ignored` with a reason in
/// DECISIONS.md.
final class AccessibilityAuditTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCMotion", "NO"] + extra
        app.launch()
        return app
    }

    /// Issues that are known and accepted (see DECISIONS.md).
    @MainActor
    private func ignored(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        false
    }

    @MainActor
    private func audit(_ app: XCUIApplication, _ screen: String) throws {
        var found: [String] = []
        try app.performAccessibilityAudit { issue in
            if self.ignored(issue) { return true }
            var element = "no element"
            if let e = issue.element, e.exists { element = "type \(e.elementType.rawValue), id '\(e.identifier)', label '\(e.label)'" }
            found.append("\(Self.name(issue.auditType)): \(issue.compactDescription) [\(element)]")
            return true
        }
        for line in found { print("AUDIT \(screen): \(line)") }
        XCTAssertTrue(found.isEmpty, "\(screen): \(found.count) accessibility issue(s):\n" + found.joined(separator: "\n"))
    }

    static func name(_ type: XCUIAccessibilityAuditType) -> String {
        let names: [(XCUIAccessibilityAuditType, String)] = [
            (.contrast, "contrast"), (.elementDetection, "elementDetection"), (.hitRegion, "hitRegion"),
            (.sufficientElementDescription, "sufficientElementDescription"), (.dynamicType, "dynamicType"),
            (.textClipped, "textClipped"), (.trait, "trait"),
        ]
        return names.first { type.contains($0.0) }?.1 ?? "type \(type.rawValue)"
    }

    @MainActor
    func testFirstRun() throws {
        let app = launch(["-RMCScreen", "map"])
        XCTAssertTrue(app.descendants(matching: .any)["firstRunTitle"].waitForExistence(timeout: 10))
        try audit(app, "first run")
    }

    @MainActor
    func testMap() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "map"])
        XCTAssertTrue(app.staticTexts["13 facts from 3 AIs · 4 known by more than one"].waitForExistence(timeout: 10))
        try audit(app, "map")
    }

    @MainActor
    func testGrade() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "grade"])
        XCTAssertTrue(app.descendants(matching: .any)["gradeCard"].waitForExistence(timeout: 10))
        try audit(app, "grade")
    }

    @MainActor
    func testPrivacy() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "privacy"])
        XCTAssertTrue(app.buttons["service-chatgpt"].waitForExistence(timeout: 10))
        try audit(app, "privacy")
    }

    @MainActor
    func testRequestPreview() throws {
        let app = launch(["-RMCSample", "YES", "-RMCJurisdiction", "us-nj", "-RMCScreen", "request-compose"])
        let email = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "dsar@openai.com")).firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        try audit(app, "request preview")
    }

    @MainActor
    func testYourData() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "data"])
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "RememberMe has no internet code")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        try audit(app, "your data")
    }
}

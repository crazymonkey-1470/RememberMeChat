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

/// Phase 2, P3: Xcode's accessibility audit on the main screens, at the top and after scrolling. Every issue on a
/// screen is listed in one failure message, so one CI run shows them all. Exclusions are filtered in `ignored` with
/// a reason in DECISIONS.md. These run in dark mode; `LightModeAccessibilityAuditTests` runs every one in light mode.
class AccessibilityAuditTests: XCTestCase {
    /// The mode every screen is audited in.
    var appearance: String { "dark" }

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCMotion", "NO", "-RMCAppearance", appearance] + extra
        app.launch()
        return app
    }

    /// Issues that are known and accepted (see DECISIONS.md).
    @MainActor
    private func ignored(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        false
    }

    /// How far above the floating tab bar the system dims scrolling content (its soft scroll edge).
    static let edgeMargin: CGFloat = 44

    /// Checks that read the screen's pixels. They run only in the first pass, at rest at the top: after a scroll they
    /// failed text measured at 14:1 and 16:1, and flagged the tab bar's glass, which mirrors the content under it
    /// (DECISIONS, 21:12). The layout checks (hit areas, clipping, text size, descriptions, traits) run in every pass.
    static let pixelChecks: XCUIAccessibilityAuditType = [.contrast, .elementDetection]

    /// The part of the screen where scrolling content is fully in the clear, so its contrast, clipping and hit area
    /// can be measured: above the tab bar and its soft edge on tab screens and, once scrolled, below the sample bar
    /// or the status bar (on a sheet, below its top edge).
    @MainActor
    private func clearArea(_ app: XCUIApplication, tabScreen: Bool, scrolled: Bool) -> CGRect {
        let window = app.windows.firstMatch.frame
        var top = window.minY
        if scrolled {
            top += tabScreen ? 54 : 120
            let sampleBar = app.buttons["clearSample"]
            if tabScreen, sampleBar.exists { top = max(top, sampleBar.frame.maxY) }
            // A page pushed on the Profile tab has a navigation bar; what scrolls under it is hidden.
            let navBar = app.navigationBars.firstMatch
            if navBar.exists, !navBar.frame.isEmpty { top = max(top, navBar.frame.maxY) }
        }
        var bottom = window.maxY
        let bar = app.tabBars.firstMatch
        if tabScreen, bar.exists, !bar.frame.isEmpty { bottom = bar.frame.minY - Self.edgeMargin }
        return CGRect(x: window.minX, y: top, width: window.width, height: max(0, bottom - top))
    }

    /// The fixed bars (the sample bar and the tab bar's items) are always audited: content never covers them.
    @MainActor
    private func isFixedBar(_ e: XCUIElement, _ app: XCUIApplication) -> Bool {
        let sampleBar = app.buttons["clearSample"]
        if sampleBar.exists {
            let row = CGRect(x: app.windows.firstMatch.frame.minX, y: sampleBar.frame.minY,
                             width: app.windows.firstMatch.frame.width, height: sampleBar.frame.height)
            if row.contains(e.frame) { return true }
        }
        let bar = app.tabBars.firstMatch
        return bar.exists && bar.frame.contains(e.frame) && bar.buttons[e.label].exists
    }

    /// Scrolls the screen's content up by about half a screen.
    @MainActor
    private func scrollDown(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 1)
    }

    /// Audits the screen at the top and after each of `scrolls` scrolls (layout checks only after a scroll). An issue
    /// on an element that isn't fully in the clear area is skipped in that pass: the element is checked in the pass
    /// where it's in the clear.
    @MainActor
    private func audit(_ app: XCUIApplication, _ screen: String, tabScreen: Bool = true, scrolls: Int = 2) throws {
        var found: [String] = []
        var pictures: [XCTAttachment] = []
        for pass in 0...scrolls {
            // Let a sheet finish sliding and fading in first: a half-faded button fails the contrast check
            // (CI run 47810496370 flagged "Share my results" and "Close" on the results card that way).
            if pass > 0 { scrollDown(app) } else { Thread.sleep(forTimeInterval: 1) }
            let clear = clearArea(app, tabScreen: tabScreen, scrolled: pass > 0)
            // The image checks get an audit of their own on the first pass, so each audit has the whole time allowed.
            let layoutChecks = XCUIAccessibilityAuditType.all.subtracting(Self.pixelChecks)
            let audits: [XCUIAccessibilityAuditType] = pass == 0 ? [Self.pixelChecks, layoutChecks] : [layoutChecks]
            var pictured = false
            for checks in audits {
                try run(app, checks, label: "\(screen) pass \(pass)\(checks == Self.pixelChecks ? " (image checks)" : "")") { issue in
                    if self.ignored(issue) { return true }
                    var element = "no element"
                    if let e = issue.element, e.exists {
                        if !e.frame.isEmpty, !clear.contains(e.frame), !self.isFixedBar(e, app) { return true }
                        element = "type \(e.elementType.rawValue), id '\(e.identifier)', \(e.frame.integral), label '\(e.label)'"
                    }
                    // A picture of the screen as the audit saw it, once a pass, goes with the failure: an issue with no
                    // element (such as text with no accessibility element) can't be pointed at any other way, and CI
                    // publishes the failures' pictures.
                    if !pictured {
                        let shot = XCTAttachment(screenshot: app.screenshot())
                        shot.name = "\(screen) pass \(pass): \(Self.name(issue.auditType))"
                        pictures.append(shot)
                        pictured = true
                    }
                    let line = "\(Self.name(issue.auditType)): \(issue.compactDescription) [\(element)]"
                    if !found.contains(line) {
                        found.append(line)
                        print("AUDIT-DETAIL \(screen) pass \(pass): \(issue.detailedDescription)")
                    }
                    return true
                }
            }
        }
        for line in found { print("AUDIT \(screen): \(line)") }
        guard !found.isEmpty else { return }
        var failure = XCTIssue(type: .assertionFailure,
                               compactDescription: "\(screen): \(found.count) accessibility issue(s):\n" + found.joined(separator: "\n"),
                               sourceCodeContext: XCTSourceCodeContext(location: XCTSourceCodeLocation(filePath: #filePath, lineNumber: #line)))
        for picture in pictures { failure.add(picture) }
        record(failure)
    }

    /// Runs one audit and prints how long it took. An audit that runs out of time is run once more, and the retry is
    /// printed (`AUDIT-RETRY`, listed in CI's report), so it's never silent; a second timeout fails the test. CI run
    /// 48884528439 timed out on the dark map while every query to the app took about 3 s instead of 0.07 s, though the
    /// same audit took 4.3 to 7.1 s on the Mac (DECISIONS, Dec 12).
    @MainActor
    private func run(_ app: XCUIApplication, _ checks: XCUIAccessibilityAuditType, label: String,
                     _ handler: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool) throws {
        for attempt in 1...2 {
            let started = Date()
            let seconds = { String(format: "%.1f", Date().timeIntervalSince(started)) }
            do {
                try app.performAccessibilityAudit(for: checks, handler)
                print("AUDIT-TIME \(label): \(seconds()) s\(attempt > 1 ? " (second try)" : "")")
                return
            } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 && attempt == 1 {
                print("AUDIT-RETRY \(label): ran out of time after \(seconds()) s, running it once more")
            }
        }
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
        XCTAssertTrue(app.staticTexts["13 facts from 3 AIs"].waitForExistence(timeout: 10))
        try audit(app, "map")
    }

    @MainActor
    func testGrade() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "grade"])
        XCTAssertTrue(app.descendants(matching: .any)["gradeCard"].waitForExistence(timeout: 10))
        try audit(app, "grade")
    }

    // Dec 10: the Profile tab and its pages.

    @MainActor
    func testYou() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "you"])
        XCTAssertTrue(app.descendants(matching: .any)["youTitle"].waitForExistence(timeout: 10))
        try audit(app, "you", scrolls: 1)
    }

    @MainActor
    func testProfile() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "profile"])
        XCTAssertTrue(app.descendants(matching: .any)["profileTitle"].waitForExistence(timeout: 10))
        try audit(app, "profile", scrolls: 3)
    }

    @MainActor
    func testTimeline() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "timeline"])
        XCTAssertTrue(app.descendants(matching: .any)["timelineTitle"].waitForExistence(timeout: 10))
        try audit(app, "timeline", scrolls: 3)
    }

    @MainActor
    func testSensitive() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "sensitive"])
        XCTAssertTrue(app.descendants(matching: .any)["sensitiveTitle"].waitForExistence(timeout: 10))
        try audit(app, "sensitive")
    }

    @MainActor
    func testCompare() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "compare"])
        XCTAssertTrue(app.descendants(matching: .any)["compareTitle"].waitForExistence(timeout: 10))
        try audit(app, "compare")
    }

    @MainActor
    func testFacts() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "facts"])
        XCTAssertTrue(app.descendants(matching: .any)["factsTitle"].waitForExistence(timeout: 10))
        try audit(app, "facts", scrolls: 3)
    }

    @MainActor
    func testChanges() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "changes"])
        XCTAssertTrue(app.descendants(matching: .any)["changesTitle"].waitForExistence(timeout: 10))
        try audit(app, "changes")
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
        try audit(app, "request preview", tabScreen: false)
    }

    @MainActor
    func testYourData() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "data"])
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "What AI Knows has no internet code")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        try audit(app, "your data", tabScreen: false)
    }

    // Overnight audit, Phase 7: the Stage 1 sheets.

    @MainActor
    func testReveal() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "reveal"])
        XCTAssertTrue(app.descendants(matching: .any)["revealCount"].waitForExistence(timeout: 10))
        try audit(app, "reveal", tabScreen: false, scrolls: 1)
    }

    @MainActor
    func testSettingsCheck() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "settings-check"])
        XCTAssertTrue(app.descendants(matching: .any)["settingsEditor"].waitForExistence(timeout: 10))
        try audit(app, "settings check", tabScreen: false, scrolls: 1)
    }

    @MainActor
    func testResultsCard() throws {
        let app = launch(["-RMCSample", "YES", "-RMCGradeSample", "YES", "-RMCScreen", "card"])
        XCTAssertTrue(app.descendants(matching: .any)["shareCard"].waitForExistence(timeout: 10))
        try audit(app, "results card", tabScreen: false, scrolls: 1)
    }

    /// Overnight audit, Phase 5: at the largest text size the grade card's tags ("Sensitive", "You told it") sat in
    /// one row that couldn't wrap, so the card grew wider than the screen and its text was cut off on the left.
    @MainActor
    func testGradeCardFitsTheScreenAtTheLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-RMCResetState", "YES", "-RMCMotion", "NO", "-RMCSample", "YES", "-RMCScreen", "grade",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let card = app.descendants(matching: .any)["gradeCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(card.frame.minX, window.minX, "card starts off screen: \(card.frame)")
        XCTAssertLessThanOrEqual(card.frame.maxX, window.maxX, "card ends off screen: \(card.frame)")
    }
}

/// Light mode (Dec 11): every audit above, contrast included, on the light colors.
final class LightModeAccessibilityAuditTests: AccessibilityAuditTests {
    override var appearance: String { "light" }

    /// A layout check at the largest text size; the mode doesn't change it, and the dark run covers it.
    @MainActor
    override func testGradeCardFitsTheScreenAtTheLargestTextSize() throws {
        throw XCTSkip("Layout only: covered by AccessibilityAuditTests")
    }
}

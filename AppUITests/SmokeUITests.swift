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
        // A backup can be restored from the first screen (phase 2 audit gap 11).
        app.buttons["restoreFromFirstRun"].tap()
        XCTAssertTrue(app.buttons["Restore from backup"].waitForExistence(timeout: 5))
    }

    // fix/trust 2h: the privacy policy is one tap from the first screen, before anything is added (guideline 5.1.1).
    @MainActor
    func testFirstRunLinksThePrivacyPolicy() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["What do your AIs know about you?"].waitForExistence(timeout: 10))
        let link = app.descendants(matching: .any)["privacyPolicyFirstRun"]
        XCTAssertTrue(link.exists)
        XCTAssertEqual(link.label, "Privacy policy")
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

    // fix/trust 2f: "Finish and send" reopens the saved draft. Before, it wrote a new letter over the person's edits
    // and saved it as a second request.
    @MainActor
    func testFinishAndSendReopensTheSameDraft() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "request-draft"])
        let finish = app.buttons["finishAndSend"]
        XCTAssertTrue(finish.waitForExistence(timeout: 10))
        finish.tap()
        let body = app.textViews["requestBody"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue((body.value as? String ?? "").contains("I wrote this line myself."), "the edit is kept")
        app.buttons["Close"].tap()
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        let rows = app.buttons.matching(identifier: "requestRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 4, "three sent requests and the one draft, not a copy of it")
    }

    // 6
    @MainActor
    func testYourDataSaysNoInternetCode() {
        let app = launch(["-RMCSample", "YES"])
        let button = app.buttons["yourDataButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(text(app, containing: "What AI Knows has no internet code").waitForExistence(timeout: 5))
    }

    // Phase 2, 6.5: review before adding.
    @MainActor
    private func pasteAndReview(_ fixture: String) -> XCUIApplication {
        let app = launch(["-RMCPasteFixture", fixture])
        let first = app.buttons["addFirstAI"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        let add = app.buttons["addToMap"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        return app
    }

    @MainActor
    func testReviewBeforeAdding() {
        let app = pasteAndReview("01-clean-fenced")
        XCTAssertTrue(app.staticTexts["7 facts from ChatGPT"].waitForExistence(timeout: 5))
        let firstRow = app.buttons["reviewRow-0"]
        XCTAssertTrue(firstRow.exists)
        firstRow.tap()
        let confirm = app.buttons["reviewAdd"]
        XCTAssertEqual(confirm.label, "Add 6 facts")
        confirm.tap()
        // Stage 1: the first result gets its own screen, then grading has four answers and the three numbers.
        XCTAssertTrue(text(app, containing: "ChatGPT thinks it knows").waitForExistence(timeout: 5))
        let reveal = app.descendants(matching: .any)["revealCount"]
        XCTAssertTrue(reveal.exists)
        XCTAssertTrue(reveal.label.contains("6"), reveal.label)
        app.buttons["revealGrade"].tap()
        let notTold = app.buttons["gradeNotTold"]
        XCTAssertTrue(notTold.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["gradeOutdated"].exists)
        XCTAssertTrue(text(app, containing: "1 of 6").exists)
        notTold.tap()
        XCTAssertTrue(text(app, containing: "2 of 6").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "6 things · 0 wrong").exists)
        XCTAssertTrue(app.buttons["checkSettings-chatgpt"].exists)
        // Grading something brings the Privacy tab.
        XCTAssertTrue(app.tabBars.buttons["Privacy"].exists)
    }

    // Phase 2, S1: a reply shared from another app opens Review, as the AI the reply names.
    @MainActor
    func testSharedReplyOpensReview() {
        let app = launch(["-RMCShareFixture", "19-nested-data"])
        XCTAssertTrue(app.staticTexts["6 facts from Claude"].waitForExistence(timeout: 10))
        XCTAssertFalse(text(app, containing: "This reply says it's from").exists)
        app.buttons["reviewAdd"].tap()
        XCTAssertTrue(text(app, containing: "Claude thinks it knows").waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["6 facts from 1 AI"].waitForExistence(timeout: 5))
        // Nothing graded yet: no Privacy tab.
        XCTAssertFalse(app.tabBars.buttons["Privacy"].exists)
    }

    // "Open ChatGPT" copies the prompt and opens ChatGPT with it. Not tapped here: it would leave the app.
    @MainActor
    func testAddOffersToOpenTheAIWithThePrompt() {
        let app = launch()
        let first = app.buttons["addFirstAI"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        let open = app.buttons["openAI"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertEqual(open.label, "Open ChatGPT")
        XCTAssertTrue(text(app, containing: "copies the prompt and starts a new chat with it").exists)
        XCTAssertTrue(text(app, containing: "Share › What AI Knows").exists)
    }

    @MainActor
    func testPlainListReviewShowsTheBanner() {
        let app = pasteAndReview("42-bulleted-list")
        XCTAssertTrue(app.staticTexts["5 facts from ChatGPT"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "This reply wasn't in the usual format, so check each item before adding.").exists)
        XCTAssertEqual(app.buttons["reviewAdd"].label, "Add 5 facts")
    }
}

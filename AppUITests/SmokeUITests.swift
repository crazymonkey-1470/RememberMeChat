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
        XCTAssertTrue(app.staticTexts["13 facts from 3 AIs"].waitForExistence(timeout: 5))
        app.buttons["chip-Claude"].tap()
        XCTAssertTrue(app.staticTexts["Claude knows 6 of 13 facts"].waitForExistence(timeout: 5))
    }

    // 4. The deck is the sample's 5 guesses (Dec 10: grade only the guesses; what you told it is Round 2, a list).
    // Dec 12 (Andrew): Grade isn't a tab; it's a card right under the profile on the Profile tab, and back goes to
    // Profile.
    @MainActor
    func testGradeSwipesAndUndo() {
        let app = launch(["-RMCSample", "YES"])
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.count, 3, "Map, Add an AI and Profile")
        XCTAssertFalse(app.tabBars.buttons["Grade"].exists)
        app.tabBars.buttons["Profile"].tap()
        let tile = app.buttons["tile-grade"]
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertTrue(tile.label.contains("5 left to grade"), tile.label)
        let profile = app.buttons["tile-profile"]
        XCTAssertLessThan(profile.frame.maxY, tile.frame.minY)
        XCTAssertLessThan(tile.frame.minY - profile.frame.maxY, 24, "right under the profile")
        tile.tap()
        let card = app.descendants(matching: .any)["gradeCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("1 of 5"), card.label)
        card.swipeRight()
        XCTAssertTrue(text(app, containing: "2 of 5").waitForExistence(timeout: 5))
        app.descendants(matching: .any)["gradeCard"].swipeLeft()
        XCTAssertTrue(text(app, containing: "3 of 5").waitForExistence(timeout: 5))
        app.buttons["gradeUndo"].tap()
        XCTAssertTrue(text(app, containing: "2 of 5").waitForExistence(timeout: 5))
        // Back on Profile, the card counts what's left; open again, the deck still counts from the start.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["youTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile.label.contains("4 left to grade"), tile.label)
        tile.tap()
        XCTAssertTrue(text(app, containing: "2 of 5").waitForExistence(timeout: 5))
    }

    // 5. Privacy is a page of the Profile tab (Dec 10).
    @MainActor
    func testPrivacyRequestReachesPreview() {
        let app = launch(["-RMCSample", "YES"])
        app.tabBars.buttons["Profile"].tap()
        let privacy = app.buttons["tile-privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        privacy.tap()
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

    // Dec 10 (Andrew): a request's list of facts folds to five, with a search box, so you don't scroll forever to
    // find the one thing you want forgotten. A search looks through every fact.
    @MainActor
    func testRequestFactsFoldAndSearch() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "request-details"])
        let showAll = app.buttons["requestFactsShowAll"]
        XCTAssertTrue(showAll.waitForExistence(timeout: 10))
        XCTAssertEqual(showAll.label, "Show all 7")
        let rows = app.buttons.matching(identifier: "requestFact")
        XCTAssertEqual(rows.count, 5, "ChatGPT's 7 sample facts fold to 5")
        let search = app.textFields["requestFactSearch"]
        search.tap()
        search.typeText("marketing\n")
        expectation(for: NSPredicate(format: "count == 1"), evaluatedWith: rows)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(rows.firstMatch.label.contains("Works in marketing"), rows.firstMatch.label)
        rows.firstMatch.tap()
        XCTAssertTrue(text(app, containing: "1 of 7 chosen").waitForExistence(timeout: 5))
        app.buttons["Clear search"].tap()
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
        showAll.tap()
        expectation(for: NSPredicate(format: "count == 7"), evaluatedWith: rows)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(showAll.label, "Show fewer")
    }

    // Send email opens Mail's composer, or the default email app through a mailto link. With neither (as in the
    // Simulator), the sheet says so and offers Copy, instead of asking "Did you send it?" (Dec 10).
    @MainActor
    func testSendEmailWithNoEmailAppSaysSo() {
        let app = launch(["-RMCSample", "YES", "-RMCJurisdiction", "us-nj", "-RMCScreen", "request-compose"])
        let send = app.buttons["sendEmail"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.tap()
        let note = app.descendants(matching: .any)["mailNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 10), "no email app in the Simulator, so the sheet says so")
        XCTAssertTrue(note.label.contains("dsar@openai.com"), note.label)
        XCTAssertTrue(app.buttons["copyRequest"].exists)
        XCTAssertFalse(app.buttons["yesSent"].exists)
    }

    // Andrew, Dec 11: the timeline shows when each AI started learning and started guessing.
    @MainActor
    func testTimelineShowsWhenEachAIStartedGuessing() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "timeline"])
        let heading = app.staticTexts["timelineHeading"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertEqual(heading.label, "Things each AI says it knew, by month")
        app.buttons["timelineFilter-guessed"].tap()
        XCTAssertEqual(heading.label, "Things each AI guessed about you, by month")
        XCTAssertTrue(app.descendants(matching: .any)["timelineChart"].exists, "the sample dates some guesses")
        let starts = app.descendants(matching: .any).matching(identifier: "timelineStart")
        XCTAssertTrue(starts.firstMatch.waitForExistence(timeout: 5) || { app.swipeUp(); return starts.firstMatch.waitForExistence(timeout: 5) }())
        XCTAssertEqual(starts.count, 3, "one line for each AI")
        XCTAssertTrue(starts.firstMatch.label.contains("First guess about you"), starts.firstMatch.label)
    }

    // Codex audit, Dec 11: going back from the preview and returning wrote a new letter over the person's edits. Now
    // the edits stay, and the new letter waits behind "Rewrite it from my choices".
    @MainActor
    func testGoingBackFromThePreviewKeepsEdits() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "request-draft"])
        let finish = app.buttons["finishAndSend"]
        XCTAssertTrue(finish.waitForExistence(timeout: 10))
        finish.tap()
        let body = app.textViews["requestBody"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        let back = app.buttons["previewBack"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        let preview = app.buttons["previewRequest"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue((body.value as? String ?? "").contains("I wrote this line myself."), "the edit is kept")
        let rewrite = app.buttons["rewriteLetter"]
        XCTAssertTrue(rewrite.waitForExistence(timeout: 5))
        rewrite.tap()
        XCTAssertFalse((body.value as? String ?? "").contains("I wrote this line myself."), "rewritten on request")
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

    // 6. Settings (Your data) is at the bottom of the Profile tab.
    @MainActor
    func testYourDataSaysNoInternetCode() {
        let app = launch(["-RMCSample", "YES"])
        let you = app.tabBars.buttons["Profile"]
        XCTAssertTrue(you.waitForExistence(timeout: 10))
        you.tap()
        let button = app.buttons["yourDataButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        if !button.isHittable { app.swipeUp() }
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
        // Round 1 is its 2 guesses. A guess can be right, wrong or out of date, but not "I never told it".
        let right = app.buttons["gradeYes"]
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["gradeOutdated"].exists)
        XCTAssertFalse(app.buttons["gradeNotTold"].exists)
        XCTAssertTrue(text(app, containing: "1 of 2").exists)
        right.tap()
        XCTAssertTrue(text(app, containing: "2 of 2").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "6 things · 0 wrong").exists)
        XCTAssertTrue(app.buttons["checkSettings-chatgpt"].exists)
        XCTAssertTrue(app.tabBars.buttons["Profile"].exists)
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
        // The Profile tab comes with the first map.
        XCTAssertTrue(app.tabBars.buttons["Profile"].exists)
    }

    // Dec 12 (Andrew): the map's title is "Visual Map of AI's Knowledge", with no "What AI Knows" label over it, and
    // Sensitive Info is a topic in Projects' place. The sample's one sensitive fact, about a person, is there, not
    // under People; the profile still lists it under People.
    @MainActor
    func testTheMapsTitleAndSensitiveInfo() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "map"])
        XCTAssertTrue(app.staticTexts["Visual Map of AI's Knowledge"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["What AI Knows"].exists)
        let sensitive = app.buttons["pill-Sensitive Info"]
        XCTAssertTrue(sensitive.exists)
        XCTAssertFalse(app.buttons["pill-People"].exists)
        XCTAssertFalse(app.buttons["pill-Projects"].exists)
        sensitive.tap()
        XCTAssertTrue(text(app, containing: "Has a sister in Denver").waitForExistence(timeout: 5))
        let profile = launch(["-RMCSample", "YES", "-RMCScreen", "profile"])
        XCTAssertTrue(profile.buttons["profileTopic-people"].waitForExistence(timeout: 10))
    }

    // Dec 10: the time slider fills the map in, month by month, from when each AI says it learned each thing.
    @MainActor
    func testTimeSliderShowsTheMapAsOfAMonth() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "map"])
        let slider = app.sliders["timeSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        XCTAssertTrue((slider.value as? String ?? "").hasPrefix("Now, 13 things"), "\(slider.value ?? "")")
        // Drag the thumb from Now to past the start, as a person would. `adjust(toNormalizedSliderPosition: 0)` failed in
        // two of three CI runs on iOS 26.5 (Dec 12): one step of this slider is about 3% of its width, so landing 1.5%
        // off the start reads as the next month. A drag that ends past the start can only stop on the first month.
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: -0.3, dy: 0.5)))
        // The sample's earliest date is ChatGPT's "Prefers short, direct answers", March 2024. A failure says where
        // the slider stopped, with a picture (CI publishes it).
        let earliest = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Mar 2024, 1 thing"), object: slider)
        if XCTWaiter().wait(for: [earliest], timeout: 5) != .completed {
            var issue = XCTIssue(type: .assertionFailure,
                                 compactDescription: "The slider reads '\(slider.value ?? "")' after moving to the start; it is at \(slider.frame)",
                                 sourceCodeContext: XCTSourceCodeContext(location: XCTSourceCodeLocation(filePath: #filePath, lineNumber: #line)))
            issue.add(XCTAttachment(screenshot: app.screenshot()))
            record(issue)
        }
        XCTAssertTrue(app.buttons["pill-Preferences"].exists)
        XCTAssertFalse(app.buttons["pill-Goals"].exists)
    }

    // Dec 10: search across every fact, on the Profile tab's All facts page.
    @MainActor
    func testSearchFindsAFact() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "facts"])
        let field = app.textFields["factSearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("python")
        XCTAssertTrue(text(app, containing: "1 found").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "Comfortable with Python").exists)
    }

    // Dec 10: the Profile tab's tiles open their pages.
    @MainActor
    func testYouTabOpensItsPages() {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "you"])
        XCTAssertTrue(app.descendants(matching: .any)["youTitle"].waitForExistence(timeout: 10))
        for (tile, title) in [("tile-profile", "profileTitle"), ("tile-timeline", "timelineTitle"),
                              ("tile-compare", "compareTitle"), ("tile-changes", "changesTitle")] {
            let button = app.buttons[tile]
            XCTAssertTrue(button.waitForExistence(timeout: 5), tile)
            button.tap()
            XCTAssertTrue(app.descendants(matching: .any)[title].waitForExistence(timeout: 5), title)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["youTitle"].waitForExistence(timeout: 5))
        }
    }

    // Build 4: adding an AI while the sample is open clears the sample first. If the saved map can't be opened,
    // the sample stays, nothing is deleted and nothing is added.
    @MainActor
    func testAnUnreadableSavedMapKeepsTheSampleWhenAddingAnAI() {
        let app = launch(["-RMCSample", "YES", "-RMCUnreadableMap", "YES", "-RMCPasteFixture", "01-clean-fenced"])
        XCTAssertTrue(app.buttons["clearSample"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Add an AI"].tap()
        let add = app.buttons["addToMap"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let confirm = app.alerts.buttons["Clear sample"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let problem = app.descendants(matching: .any)["sampleProblem"]
        XCTAssertTrue(problem.waitForExistence(timeout: 5))
        XCTAssertEqual(problem.label, "Your saved map couldn't be opened, so the sample stays for now. Nothing was deleted.")
        XCTAssertTrue(app.buttons["clearSample"].exists)
        XCTAssertFalse(app.staticTexts["7 facts from ChatGPT"].waitForExistence(timeout: 2), "nothing is read or added")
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
    func testProviderPromptHandoff() {
        let app = launch(["-RMCScreen", "add"])
        for (label, title, canShare) in [
            ("Claude", "Open Claude", false),
            ("Gemini", "Copy & open Gemini", true),
            ("Grok", "Open Grok", false),
            ("Copilot", "Copy & open Copilot on the web", true)
        ] {
            let pick = app.buttons["pick-\(label)"]
            XCTAssertTrue(pick.waitForExistence(timeout: 10))
            pick.tap()
            XCTAssertEqual(app.buttons["openAI"].label, title)
            XCTAssertEqual(app.buttons["sharePrompt"].exists, canShare)
            XCTAssertTrue(app.staticTexts["aiTip"].exists)
            XCTAssertEqual(app.buttons["copyPrompt"].label, "Copy the prompt")
        }
    }

    @MainActor
    func testProfileAndSensitiveDisclosuresExposeTheirState() {
        let profile = launch(["-RMCSample", "YES", "-RMCScreen", "profile"])
        let work = profile.buttons["profileTopic-work"]
        XCTAssertTrue(work.waitForExistence(timeout: 10))
        XCTAssertEqual(work.value as? String, "Closed")
        let fact = profile.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Manages a small team")).firstMatch
        XCTAssertFalse(fact.exists)
        if !work.isHittable { profile.swipeUp() }
        work.tap()
        XCTAssertEqual(work.value as? String, "Open")
        XCTAssertTrue(fact.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(fact.frame.height, 44, "The expanded profile fact needs a full-sized hit area")
        work.tap()
        XCTAssertEqual(work.value as? String, "Closed")
        XCTAssertFalse(fact.exists)

        let sensitive = launch(["-RMCSample", "YES", "-RMCScreen", "sensitive"])
        let people = sensitive.buttons["sensitiveGroup-people"]
        XCTAssertTrue(people.waitForExistence(timeout: 10))
        XCTAssertEqual(people.value as? String, "Closed")
        people.tap()
        XCTAssertEqual(people.value as? String, "Open")
        XCTAssertTrue(sensitive.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Has a sister in Denver")).firstMatch.exists)
        people.tap()
        XCTAssertEqual(people.value as? String, "Closed")
    }

    @MainActor
    func testPlainListReviewShowsTheBanner() {
        let app = pasteAndReview("42-bulleted-list")
        XCTAssertTrue(app.staticTexts["5 facts from ChatGPT"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "This reply wasn't in the usual format, so check each item before adding.").exists)
        XCTAssertEqual(app.buttons["reviewAdd"].label, "Add 5 facts")
    }

    // Light mode (Dec 11)

    /// How bright the screen is at a point of plain background (0 black, 1 white), from a screenshot.
    @MainActor
    private func brightness(_ app: XCUIApplication, x: Double = 0.01, y: Double = 0.5) -> Double {
        Thread.sleep(forTimeInterval: 1) // let the change finish
        guard let image = app.screenshot().image.cgImage,
              let pixel = image.cropping(to: CGRect(x: Int(Double(image.width) * x), y: Int(Double(image.height) * y),
                                                    width: 1, height: 1)) else { return -1 }
        var rgba = [UInt8](repeating: 0, count: 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        return drawn ? Double(Int(rgba[0]) + Int(rgba[1]) + Int(rgba[2])) / (3 * 255) : -1
    }

    /// Appearance in Settings: Match iPhone at first, then Light and Dark change the whole screen, and Match iPhone
    /// goes back to the iPhone's own setting.
    @MainActor
    func testAppearanceSwitchesBetweenLightAndDark() throws {
        let app = launch(["-RMCSample", "YES", "-RMCScreen", "data"])
        let system = app.buttons["pick-Match iPhone"]
        XCTAssertTrue(system.waitForExistence(timeout: 10))
        XCTAssertTrue(system.isSelected)
        let iPhone = brightness(app)

        app.buttons["pick-Light"].tap()
        XCTAssertTrue(app.buttons["pick-Light"].isSelected)
        XCTAssertGreaterThan(brightness(app), 0.8, "Light should give a light background")

        app.buttons["pick-Dark"].tap()
        XCTAssertTrue(app.buttons["pick-Dark"].isSelected)
        XCTAssertLessThan(brightness(app), 0.2, "Dark should give a dark background")

        system.tap()
        XCTAssertTrue(system.isSelected)
        XCTAssertEqual(brightness(app), iPhone, accuracy: 0.05, "Match iPhone should go back to the iPhone's setting")
    }
}

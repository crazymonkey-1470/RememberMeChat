import XCTest
@testable import RMCCore

final class ScoreTests: XCTestCase {
    func graded() -> Vault {
        var v = sampleVault()
        SamplePerson.applyGradingScenario(to: &v, now: day())
        return v
    }

    func testGradingScenario() {
        let v = graded()
        let scores = v.scores()
        XCTAssertEqual(scores.map(\.aiKey), ["claude", "chatgpt", "gemini"])
        XCTAssertEqual(scores.map(\.percent), [100, 86, 60])
        XCTAssertEqual(scores.map(\.graded), [6, 7, 5])
        XCTAssertEqual(scores[1].line, "7 graded · 86% right")
        let wrong = v.wrongGuesses()
        XCTAssertEqual(wrong.count, 3)
        XCTAssertEqual(wrong.first?.text, "Has a cat named Biscuit")
        XCTAssertEqual(Set(wrong.map(\.text)), ["Works in marketing", "Enjoys cooking on weekends", "Has a cat named Biscuit"])
        XCTAssertTrue(v.gradeDeck().isEmpty)
    }

    func testUnderThreeShowsNoPercent() {
        var v = sampleVault()
        v.grade(factId: v.fact(text: "Learning Spanish")!.id, .yes, now: day())
        v.grade(factId: v.fact(text: "Follows AI news")!.id, .no, now: day())
        let claude = v.scores().first { $0.aiKey == "claude" }!
        XCTAssertEqual(claude.graded, 2)
        XCTAssertNil(claude.percent)
        XCTAssertEqual(claude.line, "Grade 1 more to score")
        let gemini = v.scores().first { $0.aiKey == "gemini" }!
        XCTAssertEqual(gemini.line, "Grade 2 more to score")
    }

    func testRoundHalfUp() {
        var v = Vault(now: day())
        let facts = (0..<8).map { #"{"text":"Fact \#($0)","basis":"stated"}"# }.joined(separator: ",")
        XCTAssertNoThrow(try v.importReply("{\"ai\":\"Claude\",\"facts\":[\(facts)]}", pickedKey: "claude", now: day()))
        let ids = v.facts.values.sorted { $0.order < $1.order }.map(\.id)
        // 1 of 8 = 12.5% → 13.
        for (i, id) in ids.enumerated() { v.grade(factId: id, i == 0 ? .yes : .no, now: day()) }
        XCTAssertEqual(v.scores().first?.percent, 13)
    }

    func testResultsCardIsNumbersOnlyUnlessAWrongGuessIsPicked() {
        let v = graded()
        let card = ResultsCardData.make(from: v, now: day())
        XCTAssertEqual(card.headline, "My AIs think they know 13 things about me.")
        // All three wrong facts are guesses (Dec 10 2026: the card leads with how many guesses were wrong). The
        // sample's AIs gave dates, so the timeline's line follows: Gemini dated 4 of its things 2026, and one of
        // them ("Enjoys cooking on weekends") is graded wrong, so it's off the map and not counted.
        XCTAssertEqual(card.lines, ["3 of their 5 guesses I checked were wrong.", "Gemini says it learned 3 things about me in 2026."])
        XCTAssertEqual(card.rows.map(\.label), ["ChatGPT", "Claude", "Gemini"])
        XCTAssertEqual(card.rows[0].line, "7 things")
        // No fact text by default.
        XCTAssertNil(card.wrongGuess)
        // Turned on: the most recent wrong guess.
        let shown = ResultsCardData.make(from: v, showWrongGuess: true)
        XCTAssertEqual(shown.wrongGuess?.text, "Has a cat named Biscuit")
        XCTAssertEqual(shown.wrongGuess?.heading, "Gemini's weirdest wrong guess")
        XCTAssertEqual(shown.wrongGuess?.quoted, "\u{201C}Has a cat named Biscuit\u{201D}")
        // Choosing a fact that isn't rejected falls back to a rejected one.
        let trueFact = v.fact(text: "Learning Spanish")!
        let tricked = ResultsCardData.make(from: v, wrongGuessId: trueFact.id, showWrongGuess: true)
        XCTAssertNotEqual(tricked.wrongGuess?.text, trueFact.text)
        XCTAssertEqual(v.grades[v.fact(text: tricked.wrongGuess!.text)!.key]?.value, .no)
        // Choosing another wrong guess works.
        let marketing = v.fact(text: "Works in marketing")!
        XCTAssertEqual(ResultsCardData.make(from: v, wrongGuessId: marketing.id, showWrongGuess: true).wrongGuess?.heading,
                       "ChatGPT's weirdest wrong guess")
        // No grades: the count, and the learned line for this year only.
        let empty = ResultsCardData.make(from: sampleVault(), now: day())
        XCTAssertEqual(empty.headline, "My AIs think they know 13 things about me.")
        XCTAssertEqual(empty.lines, ["Gemini says it learned 4 things about me in 2026."])
        XCTAssertTrue(ResultsCardData.make(from: sampleVault(), now: date("2027-01-15")).lines.isEmpty)
        XCTAssertNil(empty.wrongGuess)
        // Nothing imported.
        XCTAssertEqual(ResultsCardData.make(from: Vault(now: day())).headline, "What do AIs know about me?")
    }

    func testResultsCardUpToFiveAIs() throws {
        var v = Vault(now: day())
        for name in ["ChatGPT", "Claude", "Gemini", "Grok", "Copilot", "Le Chat"] {
            let facts = (0..<3).map { #"{"text":"\#(name) fact \#($0)","basis":"stated"}"# }.joined(separator: ",")
            let key = ServiceRegistry.shared.match(name).key
            try v.importReply("{\"ai\":\"\(name)\",\"facts\":[\(facts)]}", pickedKey: key, pickedLabel: name, now: day())
        }
        for f in v.facts.values { v.grade(factId: f.id, .yes, now: day()) }
        XCTAssertEqual(v.scores().count, 6)
        XCTAssertEqual(ResultsCardData.make(from: v).rows.count, 5)
    }
}

final class ProfileTests: XCTestCase {
    func testSampleProfile() {
        let expected = """
        About me (from my What AI Knows profile, updated 2026-12-05). Use it to tailor your answers, and ask me if something seems out of date.
        Work: Manages a small team.
        Skills: Learning Spanish.
        Goals: Training for a half marathon; Wants to launch a side project.
        Preferences: Prefers short, direct answers; Likes examples over theory.
        Interests: Cooks on weekends.
        """
        XCTAssertEqual(sampleVault().profileText(date: day(), timeZone: utc), expected)
    }

    func testToggles() {
        let v = sampleVault()
        let guesses = v.profileText(options: ProfileOptions(includeGuesses: true), date: day(), timeZone: utc)
        XCTAssertTrue(guesses.contains("Work: Works in marketing; Manages a small team."))
        XCTAssertTrue(guesses.contains("Other: Has a cat named Biscuit."))
        XCTAssertFalse(guesses.contains("People:"))
        let sensitive = v.profileText(options: ProfileOptions(includeSensitive: true), date: day(), timeZone: utc)
        XCTAssertTrue(sensitive.contains("People: Has a sister in Denver."))
        XCTAssertFalse(sensitive.contains("Works in marketing"))
    }

    /// The copy leaves out everything the Sensitive page lists, not only the people, health and values topics
    /// (Codex audit, Dec 11: an address, a salary and a contact detail filed under other topics were copied).
    func testSensitiveWordsAreLeftOutWhateverTheTopic() throws {
        var v = Vault(now: day())
        try v.importReply(#"{"ai":"Claude","facts":[{"text":"Lives in Austin","category":"other","basis":"stated"},{"text":"Earns a salary of about 90k","category":"work","basis":"stated"},{"text":"Prefers a phone number over email for work","category":"preferences","basis":"stated"},{"text":"Likes tea","category":"preferences","basis":"stated"}]}"#, pickedKey: "claude", now: day())
        let text = v.profileText(date: day(), timeZone: utc)
        XCTAssertTrue(text.hasSuffix("\nPreferences: Likes tea."), text)
        XCTAssertFalse(text.contains("Austin"))
        XCTAssertFalse(text.contains("salary"))
        XCTAssertFalse(text.contains("phone number"))
        XCTAssertEqual(v.sensitiveLeftOut(options: ProfileOptions()), 3)
        let all = v.profileText(options: ProfileOptions(includeSensitive: true), date: day(), timeZone: utc)
        XCTAssertTrue(all.contains("Lives in Austin"))
        XCTAssertEqual(v.sensitiveLeftOut(options: ProfileOptions(includeSensitive: true)), 0)
    }

    func testTrailingPeriodStrippedAndRejectedLeftOut() throws {
        var v = Vault(now: day())
        try v.importReply(#"{"ai":"Claude","facts":[{"text":"Likes tea.","category":"preferences","basis":"stated"},{"text":"Hates jazz","category":"preferences","basis":"stated"}]}"#, pickedKey: "claude", now: day())
        v.grade(factId: v.fact(text: "Hates jazz")!.id, .no, now: day())
        XCTAssertTrue(v.profileText(date: day(), timeZone: utc).hasSuffix("\nPreferences: Likes tea."))
        // A confirmed guess is included without the toggle.
        var s = sampleVault()
        s.grade(factId: s.fact(text: "Works in marketing")!.id, .yes, now: day())
        XCTAssertTrue(s.profileText(date: day(), timeZone: utc).contains("Work: Works in marketing; Manages a small team."))
    }

    func testMarkdownLeavesOutRejectedAndDeleted() {
        var v = sampleVault()
        v.grade(factId: v.fact(text: "Works in marketing")!.id, .no, now: day())
        v.delete(factId: v.fact(text: "Learning Spanish")!.id, now: day())
        let md = v.markdownExport(date: day(), timeZone: utc)
        XCTAssertFalse(md.contains("Works in marketing"))
        XCTAssertFalse(md.contains("Learning Spanish"))
        XCTAssertTrue(md.contains("## Preferences"))
        XCTAssertTrue(md.contains("- Prefers short, direct answers (ChatGPT, Claude, Gemini; told)"))
        XCTAssertTrue(md.contains("- Comfortable with Python (ChatGPT, Gemini; guessed)"))
        XCTAssertFalse(md.contains("## Skills\n\n## "))
    }
}

final class BackupTests: XCTestCase {
    func testRoundTrip() throws {
        var v = sampleVault()
        SamplePerson.applyGradingScenario(to: &v, now: day())
        v.settings.name = "Sam Rivera"
        v.privacyRequests.append(PrivacyRequest(id: "r1", aiKey: "chatgpt", kinds: [.access, .delete], jurisdictionId: "us-nj",
                                                subject: "S", body: "B", channel: .email("dsar@openai.com"), createdAt: day()))
        let data = try Backup.encode(v, exportedAt: day())
        XCTAssertEqual(try Backup.decode(data), v)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"rmc_backup\" : 1"))
        XCTAssertTrue(text.contains("\"exportedAt\" : \"2026-12-05T12:00:00Z\""))
        XCTAssertEqual(Backup.fileName(date: day(), timeZone: utc), "What AI Knows backup 2026-12-05.json")
        XCTAssertEqual(Backup.markdownFileName(date: day(), timeZone: utc), "What AI Knows 2026-12-05.md")
        XCTAssertEqual(try Backup.decodeVault(Backup.encodeVault(v)), v)
    }

    func testRejects() throws {
        let v = sampleVault()
        let good = try JSONSerialization.jsonObject(with: Backup.encode(v, exportedAt: day())) as! [String: Any]
        func data(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: o) }
        XCTAssertThrowsError(try Backup.decode(Data("not json".utf8))) { XCTAssertEqual($0 as? BackupError, BackupError()) }
        var noMarker = good; noMarker.removeValue(forKey: "rmc_backup")
        XCTAssertThrowsError(try Backup.decode(data(noMarker)))
        var wrongMarker = good; wrongMarker["rmc_backup"] = 2
        XCTAssertThrowsError(try Backup.decode(data(wrongMarker)))
        var future = good
        var vault = future["vault"] as! [String: Any]; vault["schema"] = 2; future["vault"] = vault
        XCTAssertThrowsError(try Backup.decode(data(future)))
        var broken = good
        var vault2 = broken["vault"] as! [String: Any]; vault2.removeValue(forKey: "facts"); broken["vault"] = vault2
        XCTAssertThrowsError(try Backup.decode(data(broken)))
        XCTAssertEqual(BackupError().errorDescription, "That file isn't a What AI Knows backup.")
    }
}

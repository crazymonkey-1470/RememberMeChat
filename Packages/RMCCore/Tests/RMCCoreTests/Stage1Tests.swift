import XCTest
@testable import RMCCore

/// Stage 1: four answers, where a fact was seen, the three numbers and the numbers-only card.
final class Stage1Tests: XCTestCase {
    private func oneAI(_ facts: [String], ai: String = "ChatGPT", key: String = "chatgpt") throws -> Vault {
        var v = Vault(now: day())
        let list = facts.map { #"{"text":"\#($0)","basis":"stated","category":"other"}"# }.joined(separator: ",")
        try v.importReply("{\"ai\":\"\(ai)\",\"facts\":[\(list)]}", pickedKey: key, now: day())
        return v
    }

    // MARK: Answers

    func testFourAnswers() throws {
        var v = try oneAI(["Lives in Newark", "Works at a bank", "Has a dog", "Runs marathons"])
        let ids = ["Lives in Newark", "Works at a bank", "Has a dog", "Runs marathons"].map { v.fact(text: $0)!.id }
        v.grade(factId: ids[0], .yes, now: day())
        v.grade(factId: ids[1], .outdated, now: day())
        v.grade(factId: ids[2], .no, now: day())
        v.grade(factId: ids[3], .notTold, now: day())
        // Wrong and out of date leave the map; both kinds of right stay.
        XCTAssertEqual(v.visibleFacts.map(\.text), ["Lives in Newark", "Runs marathons"])
        XCTAssertEqual(v.displayState(of: v.facts[ids[1]]!), .rejected)
        XCTAssertEqual(v.displayState(of: v.facts[ids[3]]!), .confirmed)
        let r = v.results()
        XCTAssertEqual(r.knows, 4)
        // Out of date is counted apart from wrong (fix/trust 2c; this said 2 before).
        XCTAssertEqual(r.wrong, 1)
        XCTAssertEqual(r.outOfDate, 1)
        XCTAssertEqual(r.notTold, 1)
        XCTAssertNil(r.notInSettings)
        XCTAssertEqual(GradeValue.notTold.label, "Right, but I never told it")
    }

    func testOldGradesStillRead() throws {
        let json = #"{"value":"no","at":0}"#.data(using: .utf8)!
        XCTAssertEqual(try JSONDecoder().decode(Grade.self, from: json).value, .no)
    }

    func testOldImportsReadAsAsked() throws {
        let json = #"{"id":"i_1","aiKey":"claude","aiLabel":"Claude","importedAt":0,"memoryAccess":[],"complete":true,"rawText":""}"#
        XCTAssertEqual(try JSONDecoder().decode(ImportRecord.self, from: json.data(using: .utf8)!).origin, .asked)
    }

    // MARK: Settings paste

    func testSettingsLinesDropScreenWordsAndBullets() {
        let paste = """
        Saved memories
        Manage
        • Is a software engineer
        2. Has two kids
        Delete
        Vegan
        Is a software engineer
        """
        XCTAssertEqual(SettingsPaste.lines(in: paste), ["Is a software engineer", "Has two kids"])
    }

    func testSettingsPasteCountsWhatIsntShown() throws {
        var v = try oneAI(["Lives in Newark", "Likes jazz", "Has a cat named Biscuit", "Is training for a marathon"])
        XCTAssertFalse(v.checkedSettings(aiKey: "chatgpt"))
        let paste = """
        User is based in Newark, NJ
        Has a cat called Biscuit
        Prefers short answers
        """
        let prepared = try SettingsPaste.prepare(paste, aiKey: "chatgpt", aiLabel: "ChatGPT")
        let result = v.apply(prepared, now: day())
        XCTAssertEqual(result.plan, .new)
        XCTAssertTrue(v.checkedSettings(aiKey: "chatgpt"))
        // Worded differently, still the same fact: not counted twice.
        XCTAssertEqual(v.facts.values.filter { !$0.deleted }.count, 5)
        XCTAssertEqual(v.notInSettings(aiKey: "chatgpt").map(\.text), ["Likes jazz", "Is training for a marathon"])
        XCTAssertEqual(v.origins(of: v.fact(text: "Lives in Newark")!), [.asked, .settings])
        XCTAssertEqual(v.origins(of: v.fact(text: "Prefers short answers")!), [.settings])
        XCTAssertEqual(v.results().notInSettings, 2)
        XCTAssertEqual(v.results().perAI.first?.line, "5 things · 2 not in its settings")
        // The reply is untouched: pasting settings never replaces it.
        XCTAssertEqual(v.imports.map(\.origin), [.asked, .settings])
        XCTAssertEqual(v.importPlan(for: "chatgpt"), .replace)
    }

    func testSecondSettingsPasteReplacesTheFirst() throws {
        var v = try oneAI(["Lives in Newark", "Likes jazz"])
        v.apply(try SettingsPaste.prepare("Lives in Newark\nPrefers tea over coffee", aiKey: "chatgpt", aiLabel: "ChatGPT"), now: day())
        XCTAssertEqual(v.notInSettings(aiKey: "chatgpt").map(\.text), ["Likes jazz"])
        let second = v.apply(try SettingsPaste.prepare("Likes jazz music\nLives in Newark", aiKey: "chatgpt", aiLabel: "ChatGPT"), now: day())
        XCTAssertEqual(second.plan, .replace)
        XCTAssertTrue(v.notInSettings(aiKey: "chatgpt").isEmpty)
        // The settings-only fact from the first paste is gone with it.
        XCTAssertNil(v.fact(text: "Prefers tea over coffee"))
        XCTAssertEqual(v.imports.filter { $0.origin == .settings }.count, 1)
    }

    func testSettingsPasteDoesntChangeForgetStatus() throws {
        var v = try oneAI(["Likes jazz", "Lives in Newark"])
        v.askToForget(aiKey: "chatgpt", factIds: [v.fact(text: "Likes jazz")!.id], now: day())
        v.apply(try SettingsPaste.prepare("Lives in Newark\nPrefers tea", aiKey: "chatgpt", aiLabel: "ChatGPT"), now: day())
        XCTAssertEqual(v.forgetRequests.values.first?.asks.first?.status, .asked)
    }

    func testNothingUsableThrows() {
        XCTAssertThrowsError(try SettingsPaste.prepare("Memory\nManage\nDelete", aiKey: "chatgpt", aiLabel: "ChatGPT"))
    }

    // MARK: Matching

    func testMatching() {
        XCTAssertTrue(FactMatch.matches("Lives in Newark", "User is based in Newark, NJ"))
        XCTAssertTrue(FactMatch.matches("Has two cats", "Has 2 cats named Tom and Jerry"))
        XCTAssertFalse(FactMatch.matches("Likes jazz", "Likes rock"))
        XCTAssertFalse(FactMatch.matches("Works in marketing", "Works in finance"))
        XCTAssertFalse(FactMatch.matches("Likes", "Loves"))
    }

    // MARK: Deck and card

    func testSensitiveFactsComeFirst() {
        let v = sampleVault()
        let deck = v.gradeDeck()
        let sensitive = deck.prefix { $0.category.isSensitive }
        XCTAssertFalse(sensitive.isEmpty)
        XCTAssertFalse(deck.dropFirst(sensitive.count).contains { $0.category.isSensitive })
    }

    func testCardWordsForOneAI() {
        let ai = AIResults(aiKey: "chatgpt", label: "ChatGPT", knows: 47, graded: 30, wrong: 9, notTold: 5, notInSettings: 6)
        let r = Results(knows: 47, graded: 30, wrong: 9, notTold: 5, notInSettings: 6, perAI: [ai])
        let words = ResultsCardData.words(for: r)
        XCTAssertEqual(words.lead, "ChatGPT thinks it knows")
        XCTAssertEqual(words.tail, "things about me.")
        XCTAssertEqual(words.lines, ["5 things I don't remember telling it.", "6 aren't in its settings.", "9 are wrong."])
        let single = Results(knows: 1, graded: 1, wrong: 1, notTold: 0, notInSettings: 1,
                             perAI: [AIResults(aiKey: "claude", label: "Claude", knows: 1, graded: 1, wrong: 1, notTold: 0, notInSettings: 1)])
        XCTAssertEqual(ResultsCardData.words(for: single).lines, ["1 isn't in its settings.", "1 is wrong."])
    }

    func testCardNeverHasFactTextByDefault() throws {
        var v = try oneAI(["Has a rare illness", "Lives in Newark", "Likes jazz"])
        for fact in v.facts.values { v.grade(factId: fact.id, .no, now: day()) }
        let card = ResultsCardData.make(from: v)
        let text = ([card.headline] + card.lines + card.rows.map(\.line) + [card.shareMessage]).joined(separator: " ")
        for fact in v.facts.values { XCTAssertFalse(text.contains(fact.text)) }
        XCTAssertTrue(card.shareMessage.hasSuffix("What does yours know? What AI Knows is free on iPhone, and it never sends your data anywhere."))
    }
}

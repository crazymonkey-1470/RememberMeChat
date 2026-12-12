import XCTest
@testable import RMCCore

/// Dec 10 2026 ideas: grade only the guesses, current vs old and one-off facts, what changed since last time,
/// the "Get more" follow-up and the check-up reminder setting.
final class GuessesAndChangesTests: XCTestCase {
    /// Claude guesses two things, ChatGPT one; "Likes jazz" is a guess because Claude marked it so.
    private func twoAIs() throws -> Vault {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [
            TestFact("Lives in Denver", category: "identity"),
            TestFact("Likes jazz", category: "interests", basis: "inferred"),
            TestFact("Is a night owl", category: "preferences", basis: "inferred"),
            TestFact("Has two kids", category: "people"),
        ]), pickedKey: "claude", now: day())
        try v.importReply(replyJSON("ChatGPT", [
            TestFact("Likes jazz", category: "interests"),
            TestFact("Works in sales", category: "work", basis: "inferred"),
        ]), pickedKey: "chatgpt", now: day())
        return v
    }

    // MARK: Guesses

    func testTheSwipeDeckHoldsOnlyGuesses() throws {
        var v = try twoAIs()
        XCTAssertEqual(Set(v.guessDeck().map(\.text)), ["Likes jazz", "Is a night owl", "Works in sales"])
        XCTAssertEqual(v.toldList().map(\.text), ["Lives in Denver", "Has two kids"], "category order: identity, then people")
        v.grade(factId: v.fact(text: "Likes jazz")!.id, .yes, now: day())
        XCTAssertEqual(Set(v.guessDeck().map(\.text)), ["Is a night owl", "Works in sales"])
        // A graded told fact stays in the list, so the mark can be changed.
        v.grade(factId: v.fact(text: "Has two kids")!.id, .notTold, now: day())
        XCTAssertEqual(v.toldList().map(\.text), ["Lives in Denver", "Has two kids"])
    }

    func testGuessScoresAndHeadlines() throws {
        var v = try twoAIs()
        var claude = v.guessScores().first { $0.aiKey == "claude" }!
        XCTAssertEqual(claude.guesses, 2)
        XCTAssertEqual(claude.headline, "Claude guessed 2 things about you.")
        v.grade(factId: v.fact(text: "Likes jazz")!.id, .yes, now: day())
        claude = v.guessScores().first { $0.aiKey == "claude" }!
        XCTAssertEqual(claude.headline, "Claude guessed 2 things about you. Of 1 checked, 0 were wrong.")
        v.grade(factId: v.fact(text: "Is a night owl")!.id, .no, now: day())
        v.grade(factId: v.fact(text: "Works in sales")!.id, .no, now: day())
        v.grade(factId: v.fact(text: "Has two kids")!.id, .notTold, now: day())
        let scores = v.guessScores()
        claude = scores.first { $0.aiKey == "claude" }!
        XCTAssertEqual([claude.graded, claude.right, claude.wrong, claude.claimedTold], [2, 1, 1, 1])
        XCTAssertNil(claude.percentRight, "under three graded guesses")
        XCTAssertEqual(claude.headline, "Claude guessed 2 things about you. 1 was wrong.")
        let chatgpt = scores.first { $0.aiKey == "chatgpt" }!
        XCTAssertEqual(chatgpt.headline, "ChatGPT guessed 1 thing about you. 1 was wrong.")
        XCTAssertEqual(chatgpt.claimedTold, 0, "ChatGPT says it was told \"Likes jazz\", which is graded right")

        var only = Vault(now: day())
        try only.importReply(replyJSON("Claude", [TestFact("Plays chess")]), pickedKey: "claude", now: day())
        XCTAssertEqual(only.guessScores().first?.headline, "Claude didn't guess anything: it only repeated what you told it.")
    }

    func testThePercentNeedsThreeGradedGuesses() {
        let score = GuessScore(aiKey: "claude", label: "Claude", guesses: 4, graded: 3, right: 2, wrong: 1, claimedTold: 0)
        XCTAssertEqual(score.percentRight, 67)
    }

    func testTheCardCountsWrongGuessesApartFromOtherWrongFacts() throws {
        var v = try twoAIs()
        v.grade(factId: v.fact(text: "Works in sales")!.id, .no, now: day())
        v.grade(factId: v.fact(text: "Is a night owl")!.id, .yes, now: day())
        v.grade(factId: v.fact(text: "Lives in Denver")!.id, .no, now: day())
        XCTAssertEqual(ResultsCardData.make(from: v).lines, ["1 of their 2 guesses I checked was wrong.", "1 more is wrong."])
    }

    // MARK: Current vs old and one-off

    func testOldAndOneOffFactsAreListedApart() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [
            TestFact("Visited Lisbon", since: "2026-03", mentions: "once"),
            TestFact("Asked about a rash", since: "2026-09", mentions: "once"),
            TestFact("Studied in Leeds", since: "2025-04"),
            TestFact("Plays guitar", since: "2024", mentions: "often"),
            TestFact("Owned a Vespa", since: "2025", mentions: "once"),
            TestFact("Drinks green tea"),
        ]), pickedKey: "claude", now: day())
        func reason(_ text: String) -> String? { v.staleReason(of: v.fact(text: text)!, now: day())?.text }
        XCTAssertEqual(reason("Visited Lisbon"), "Came up once, in Mar 2026", "9 months old")
        XCTAssertNil(reason("Asked about a rash"), "came up once, but only 3 months ago")
        XCTAssertEqual(reason("Studied in Leeds"), "Learned in Apr 2025", "20 months old")
        XCTAssertNil(reason("Plays guitar"), "old, but it comes up often")
        XCTAssertEqual(reason("Owned a Vespa"), "Came up once, in 2025", "a year alone counts from its July: 17 months")
        XCTAssertNil(reason("Drinks green tea"), "no date: part of the current picture")
        let split = v.freshnessSplit(now: day())
        XCTAssertEqual(split.current.map(\.text), ["Asked about a rash", "Plays guitar", "Drinks green tea"])
        XCTAssertEqual(split.stale.map(\.text), ["Visited Lisbon", "Studied in Leeds", "Owned a Vespa"])
    }

    func testOneAISayingOftenKeepsAFactCurrent() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Runs marathons", since: "2026-01", mentions: "once")]),
                          pickedKey: "claude", now: day())
        XCTAssertNotNil(v.staleReason(of: v.fact(text: "Runs marathons")!, now: day()))
        try v.importReply(replyJSON("ChatGPT", [TestFact("Runs marathons", since: "2026-02", mentions: "often")]),
                          pickedKey: "chatgpt", now: day())
        XCTAssertNil(v.staleReason(of: v.fact(text: "Runs marathons")!, now: day()))
    }

    // MARK: What changed since last time

    func testAFreshReplyRecordsWhatChanged() throws {
        var v = Vault(now: day())
        let first = try v.importReply(replyJSON("Claude", [TestFact("Likes jazz"), TestFact("Plays chess"), TestFact("Owns a bike")]),
                                      pickedKey: "claude", now: day())
        XCTAssertNil(first.changes)
        XCTAssertNil(v.latestChanges(for: "claude"))
        let second = try v.importReply(replyJSON("Claude", [TestFact("Plays chess"), TestFact("Owns a bike"), TestFact("Speaks Dutch")]),
                                       pickedKey: "claude", now: day(3))
        let changes = try XCTUnwrap(second.changes)
        XCTAssertEqual(v.latestChanges(for: "claude"), changes)
        XCTAssertEqual(changes.added, [v.fact(text: "Speaks Dutch")!.key])
        XCTAssertEqual(changes.dropped.map(\.text), ["Likes jazz"])
        XCTAssertEqual(changes.previousAt, day())
        XCTAssertEqual(changes.at, day(3))
        XCTAssertEqual(changes.line, "1 new thing · 1 it no longer mentions")
        XCTAssertNil(v.fact(text: "Likes jazz"), "a dropped fact no AI reports leaves the map; its text stays in the changes")
        XCTAssertEqual(v.historyPoints(for: "claude").map(\.facts), [3, 3])
        XCTAssertEqual(v.historyPoints(for: "claude").map(\.at), [day(), day(3)])
        XCTAssertTrue(v.historyPoints(for: "chatgpt").isEmpty)
    }

    func testAnUnfinishedReplyRecordsNothingYet() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Likes jazz")]), pickedKey: "claude", now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Plays chess")], complete: false), pickedKey: "claude", now: day(1))
        XCTAssertNil(v.latestChanges(for: "claude"))
        XCTAssertEqual(v.historyPoints(for: "claude").map(\.facts), [1])
    }

    func testChangeLines() {
        let none = ImportChanges(aiKey: "claude", at: day(), previousAt: nil, added: [], dropped: [])
        XCTAssertTrue(none.isEmpty)
        XCTAssertEqual(none.line, "Nothing changed")
        let some = ImportChanges(aiKey: "claude", at: day(), previousAt: nil, added: ["a", "b"],
                                 dropped: [.init(key: "c", text: "C"), .init(key: "d", text: "D")])
        XCTAssertEqual(some.line, "2 new things · 2 it no longer mentions")
    }

    // MARK: Saved files from before Dec 10 still open

    func testOlderVaultsAndSettingsStillOpen() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Likes jazz")]), pickedKey: "claude", now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Plays chess")]), pickedKey: "claude", now: day(1))
        v.settings.checkupReminder = true
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Backup.encodeVault(v)) as? [String: Any])
        XCTAssertNotNil(object["changes"])
        XCTAssertNotNil(object["history"])
        object["changes"] = nil
        object["history"] = nil
        var settings = try XCTUnwrap(object["settings"] as? [String: Any])
        settings["checkupReminder"] = nil
        object["settings"] = settings
        let old = try Backup.decodeVault(JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.changes)
        XCTAssertNil(old.history)
        XCTAssertNil(old.settings.checkupReminder)
        XCTAssertEqual(old.visibleFacts.map(\.text), ["Plays chess"])
    }

    /// Light mode (Dec 11): a file saved before it follows the iPhone, and a choice survives saving and opening.
    func testTheLightOrDarkChoiceIsSavedAndOlderFilesFollowTheIPhone() throws {
        var v = Vault(now: day())
        XCTAssertNil(v.settings.appearance)
        v.settings.appearance = "light"
        let saved = try Backup.encodeVault(v)
        XCTAssertEqual(try Backup.decodeVault(saved).settings.appearance, "light")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        var settings = try XCTUnwrap(object["settings"] as? [String: Any])
        settings["appearance"] = nil
        object["settings"] = settings
        XCTAssertNil(try Backup.decodeVault(JSONSerialization.data(withJSONObject: object)).settings.appearance)
    }

    // MARK: Get more

    func testGetMoreAsksAgainTopicByTopicWithAHint() {
        let gemini = Prompts.more(aiKey: "gemini")
        XCTAssertTrue(gemini.contains("one topic at a time"))
        XCTAssertTrue(gemini.contains("connected Google apps"))
        XCTAssertTrue(gemini.contains("exactly the same JSON format"))
        XCTAssertTrue(Prompts.more(aiKey: "chatgpt").contains("memory summary"))
        XCTAssertTrue(Prompts.more(aiKey: "muse").contains("Memory.md"))
        let other = Prompts.more(aiKey: "other:perplexity")
        XCTAssertTrue(other.contains("preferences.\n\nThen send"), "no hint, no stray space")
        for key in ["chatgpt", "claude", "gemini", "grok", "copilot", "muse", "other", "other:perplexity"] {
            XCTAssertFalse(Prompts.more(aiKey: key).contains("{{"), key)
        }
        for info in ServiceRegistry.shared.services where info.key != "other" {
            XCTAssertFalse(info.more?.isEmpty ?? true, "\(info.key) has a Get more hint")
        }
    }
}

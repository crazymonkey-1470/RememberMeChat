import XCTest
@testable import RMCCore

/// Dec 10 2026 ideas: the Sensitive list, search, "Which AI knows you best", the timeline, the tidy-up nudge and
/// the monthly check-up.
final class InsightsTests: XCTestCase {
    // RMCCore.Category in full: on macOS a bare Category also matches the Objective-C runtime's Category type.
    private func kinds(_ text: String, category: RMCCore.Category = .other) -> [SensitiveKind] {
        SensitiveKind.kinds(of: Fact(id: "f", key: "k", text: text, category: category, scope: .personal, order: 0, sources: [], createdAt: day()))
    }

    // MARK: Sensitive

    func testSensitiveKindsFromWords() {
        XCTAssertEqual(kinds("Takes medication for ADHD"), [.health])
        XCTAssertEqual(kinds("Pays off a student loan"), [.money])
        XCTAssertEqual(kinds("Lives in Denver"), [.home])
        XCTAssertEqual(kinds("Uses the handle @skyline"), [.contact])
        XCTAssertEqual(kinds("Has a daughter named Mia"), [.people])
        XCTAssertEqual(kinds("Friends with Sam from school"), [.people])
        XCTAssertEqual(kinds("Voted in the 2024 election"), [.beliefs])
        XCTAssertEqual(kinds("Is suing a former landlord"), [.legal])
        XCTAssertEqual(kinds("Moved to Austin with her husband"), [.home, .people])
    }

    func testSensitiveWordsDontCatchLookalikes() {
        for text in ["Likes songs by Adele", "Works as an accountant", "Plays chess", "Is friendly with strangers",
                     "Reads investigative journalism", "Is a medieval history buff", "Enjoys taxidermy documentaries",
                     "Collects vintage kidney-shaped tables"] {
            XCTAssertEqual(kinds(text), [], text)
        }
    }

    func testSensitiveCategoriesCountWithoutAWord() {
        XCTAssertEqual(kinds("Sleeps badly", category: .health), [.health])
        XCTAssertEqual(kinds("Close to Jordan", category: .people), [.people])
        XCTAssertEqual(kinds("Cares about fairness", category: .values), [.beliefs])
    }

    func testSensitiveGroupsPutEachFactOnce() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [
            TestFact("Moved to Austin with her husband"), TestFact("Has asthma", category: "health"),
            TestFact("Plays chess"), TestFact("Owes money on a car loan"),
        ]), pickedKey: "claude", now: day())
        let groups = v.sensitiveGroups()
        XCTAssertEqual(groups.map(\.kind), [.health, .money, .home])
        XCTAssertEqual(groups.last?.facts.map(\.text), ["Moved to Austin with her husband"])
        XCTAssertEqual(v.sensitiveCount, 3)
    }

    // MARK: Search

    func testSearchIgnoresCaseAndAccentsAndNeedsEveryWord() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Runs a café", category: "work"), TestFact("Likes jazz", category: "interests")]),
                          pickedKey: "claude", now: day())
        try v.importReply(replyJSON("ChatGPT", [TestFact("Likes jazz", category: "interests"), TestFact("Plays chess")]),
                          pickedKey: "chatgpt", now: day())
        XCTAssertEqual(v.search("CAFE").map(\.text), ["Runs a café"])
        XCTAssertEqual(v.search("jazz chatgpt").map(\.text), ["Likes jazz"], "AI names count")
        XCTAssertEqual(v.search("chess claude").map(\.text), [])
        XCTAssertEqual(v.search("work").map(\.text), ["Runs a café"], "category names count")
        XCTAssertTrue(v.search("   ").isEmpty)
    }

    /// The same rule picks facts in a privacy request (Dec 10).
    func testSearchTextMatchesEveryWordIgnoringCaseAndAccents() {
        XCTAssertTrue(SearchText.matches("CAFE runs", "Runs a café · Work"))
        XCTAssertTrue(SearchText.matches("  sister ", "Has a sister in Denver"))
        XCTAssertFalse(SearchText.matches("sister boston", "Has a sister in Denver"), "every word must appear")
        XCTAssertFalse(SearchText.matches("", "Has a sister in Denver"))
        XCTAssertFalse(SearchText.matches("   ", "Has a sister in Denver"))
    }

    // MARK: Which AI knows you best

    func testComparison() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [
            TestFact("Likes jazz", category: "interests"), TestFact("Plays chess", category: "interests"),
            TestFact("Works in sales", category: "work"), TestFact("Lives in Denver", category: "identity"),
        ]), pickedKey: "claude", now: day())
        XCTAssertNil(v.comparison().best)
        XCTAssertEqual(v.comparison().headline, "Add a second AI to compare them.")
        try v.importReply(replyJSON("ChatGPT", [TestFact("Likes jazz", category: "interests"), TestFact("Speaks Dutch", category: "skills")]),
                          pickedKey: "chatgpt", now: day())
        let c = v.comparison()
        XCTAssertEqual(c.columns.map(\.total), [4, 2])
        XCTAssertEqual(c.columns.map(\.percentOfAll), [80, 40])
        XCTAssertEqual(c.headline, "Claude knows the most: 80% of everything on your map.")
        XCTAssertEqual(c.categories, [.identity, .work, .skills, .interests])
        XCTAssertEqual(c.leader(in: .interests)?.aiKey, "claude")
        XCTAssertEqual(c.leader(in: .skills)?.aiKey, "chatgpt")
        XCTAssertNil(c.leader(in: .health))

        var tie = Vault(now: day())
        try tie.importReply(replyJSON("Claude", [TestFact("Likes jazz")]), pickedKey: "claude", now: day())
        try tie.importReply(replyJSON("ChatGPT", [TestFact("Plays chess")]), pickedKey: "chatgpt", now: day())
        XCTAssertEqual(tie.comparison().headline, "They know about as much as each other.")
        XCTAssertNil(tie.comparison().leader(in: .other))
    }

    // MARK: Timeline

    private func dated() throws -> Vault {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Likes jazz", since: "2026-01"), TestFact("Plays chess", since: "2026-03"),
                                               TestFact("Owns a bike")]), pickedKey: "claude", now: day())
        try v.importReply(replyJSON("ChatGPT", [TestFact("Likes jazz", since: "2025-12"), TestFact("Speaks Dutch", since: "2026-03")]),
                          pickedKey: "chatgpt", now: day())
        return v
    }

    func testTheTimelineCountsWhatEachAISaysItKnewByEachMonth() throws {
        let t = try dated().learnedTimeline(now: day())
        XCTAssertEqual(t.months.first, Month(year: 2025, month: 12))
        XCTAssertEqual(t.months.last, Month(year: 2026, month: 12))
        XCTAssertEqual(t.months.count, 13)
        func totals(_ ai: String) -> [Int] { t.points.filter { $0.aiKey == ai }.map(\.total) }
        XCTAssertEqual(totals("claude"), [0, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(totals("chatgpt"), [1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(t.undated, ["claude": 1, "chatgpt": 0])
        XCTAssertEqual(t.dated, 3)
        XCTAssertFalse(t.isEmpty)
        XCTAssertTrue(Vault(now: day()).learnedTimeline(now: day()).isEmpty)
    }

    func testTheMapAsOfAMonth() throws {
        let v = try dated()
        XCTAssertEqual(v.factsKnown(asOf: Month(year: 2026, month: 2)).map(\.text), ["Likes jazz"])
        XCTAssertEqual(Set(v.factsKnown(asOf: Month(year: 2026, month: 3)).map(\.text)), ["Likes jazz", "Plays chess", "Speaks Dutch"])
        XCTAssertEqual(v.factsKnown(asOf: nil).count, 4, "now: undated facts too")
        let early = v.mapGroups(facts: v.factsKnown(asOf: Month(year: 2026, month: 2)))
        XCTAssertEqual(early.map(\.facts.count), [1], "the map as of February: one fact in one pill")
        XCTAssertEqual(v.mapGroups(facts: nil), v.mapGroups())
        XCTAssertEqual(v.learnedMostLine(year: 2026), "Claude says it learned 2 things about you in 2026.")
        XCTAssertEqual(v.learnedMostLine(year: 2026, about: "me"), "Claude says it learned 2 things about me in 2026.")
        XCTAssertNil(v.learnedMostLine(year: 2020))
    }

    func testMonths() {
        let dec = Month(day())
        XCTAssertEqual(dec, Month(year: 2026, month: 12))
        XCTAssertEqual(dec.label, "Dec 2026")
        XCTAssertEqual(dec.next, Month(year: 2027, month: 1))
        XCTAssertEqual(Month(LearnedDate.parse("2025")!), Month(year: 2025, month: 1), "a year alone is its January")
        XCTAssertEqual(Month(year: 2026, month: 4).start, date("2026-04-01").addingTimeInterval(-12 * 3600))
    }

    // MARK: Tidy-up nudge and check-up

    func testTidyIsSuggestedWhenSeveralAIsShareAlmostNothing() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Claude", (1...6).map { TestFact("Claude fact \($0)") }), pickedKey: "claude", now: day())
        XCTAssertFalse(v.suggestsTidy, "one AI")
        try v.importReply(replyJSON("ChatGPT", (1...6).map { TestFact("ChatGPT fact \($0)") }), pickedKey: "chatgpt", now: day())
        XCTAssertTrue(v.suggestsTidy)
        XCTAssertTrue(Nudges.current(vault: v, now: day()).contains { $0.kind == .tidy })
        XCTAssertFalse(Nudges.current(vault: v, now: day(), isSample: true).contains { $0.kind == .tidy })
        try v.importReply(replyJSON("Gemini", [TestFact("Claude fact 1")]), pickedKey: "gemini", now: day())
        XCTAssertFalse(v.suggestsTidy, "1 of 12 in common is enough to show the tidy-up has something to start from")
        XCTAssertFalse(sampleVault().suggestsTidy)
    }

    func testCheckupIsAMonthAfterTheLatestReply() throws {
        var v = Vault(now: day())
        XCTAssertNil(Checkup.due(for: v))
        try v.importReply(replyJSON("Claude", [TestFact("Likes jazz")]), pickedKey: "claude", now: day())
        try v.importReply(replyJSON("ChatGPT", [TestFact("Plays chess")]), pickedKey: "chatgpt", now: day(2))
        XCTAssertEqual(Checkup.due(for: v), day(32))
    }
}

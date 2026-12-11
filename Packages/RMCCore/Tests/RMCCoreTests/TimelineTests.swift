import XCTest
@testable import RMCCore

/// The timeline's told and guessed views, and when each AI started learning and guessing (Andrew, Dec 11: "people can
/// clearly see when AI started really learning and inferring about them").
final class TimelineTests: XCTestCase {
    private func vault() throws -> Vault {
        var v = Vault(now: day())
        try v.importReply(replyJSON("ChatGPT", [
            TestFact("Likes jazz", since: "2024-03"),
            TestFact("Works in marketing", since: "2025-09"),
            TestFact("Plays chess", since: "2025-09"),
            TestFact("Probably a night owl", basis: "inferred", since: "2024-06"),
            TestFact("Probably has a dog", basis: "inferred", since: "2025-09"),
            TestFact("Speaks Dutch"),
        ]), pickedKey: "chatgpt", now: day())
        try v.importReply(replyJSON("Claude", [TestFact("Likes jazz", since: "2026-01")]), pickedKey: "claude", now: day())
        return v
    }

    func testToldAndGuessedSplitTheLines() throws {
        let v = try vault()
        let now = date("2026-12-05")
        let all = v.learnedTimeline(now: now)
        let told = v.learnedTimeline(now: now, filter: .told)
        let guessed = v.learnedTimeline(now: now, filter: .guessed)
        XCTAssertEqual(told.months, all.months, "the same axis whatever the filter")
        func last(_ t: LearnedTimeline, _ ai: String) -> Int? { t.points.last { $0.aiKey == ai }?.total }
        XCTAssertEqual(last(all, "chatgpt"), 5)
        XCTAssertEqual(last(told, "chatgpt"), 3)
        XCTAssertEqual(last(guessed, "chatgpt"), 2)
        XCTAssertNil(last(guessed, "claude"), "Claude dated no guesses")
        XCTAssertEqual(guessed.undated["chatgpt"], 0)
        XCTAssertEqual(told.undated["chatgpt"], 1, "Speaks Dutch has no date")
        XCTAssertFalse(guessed.isEmpty)
    }

    func testMilestonesSayWhenEachAIStarted() throws {
        let v = try vault()
        let m = v.timelineMilestones()
        XCTAssertEqual(m.map(\.aiKey), ["chatgpt", "claude"])
        XCTAssertEqual(m[0].firstLearned, Month(year: 2024, month: 3))
        XCTAssertEqual(m[0].firstGuess, Month(year: 2024, month: 6))
        XCTAssertEqual(m[0].busiestMonth, Month(year: 2025, month: 9))
        XCTAssertEqual(m[0].busiestCount, 3)
        XCTAssertEqual(m[0].guessed, 2)
        XCTAssertEqual(Vault.milestoneText(m[0]),
                       "Started learning about you in \(Month(year: 2024, month: 3).label). First guess about you: \(Month(year: 2024, month: 6).label). Learned the most in \(Month(year: 2025, month: 9).label) (3 things).")
        XCTAssertEqual(Vault.milestoneText(m[1]), "Started learning about you in \(Month(year: 2026, month: 1).label). No dated guesses.")
    }
}

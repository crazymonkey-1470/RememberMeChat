import XCTest
@testable import RMCCore

/// "since": when an AI says it first learned a fact (its own estimate), kept per AI for a timeline later.
final class SinceTests: XCTestCase {
    private func reply(_ ai: String, _ facts: [(String, String?)]) -> String {
        let items = facts.map { text, since in
            #"{"text":"\#(text)","category":"work","scope":"work","basis":"stated","source":"past_chats""#
                + (since.map { #","since":"\#($0)""# } ?? "") + "}"
        }
        return #"{"rmc":"0.1","ai":"\#(ai)","memory_access":["past_chats"],"complete":true,"facts":[\#(items.joined(separator: ","))]}"#
    }

    func testReadsTheWaysAIsWriteADate() {
        let cases: [(String, String?)] = [
            ("2026-04", "2026-04"), ("2026-4", "2026-04"), ("2026/04", "2026-04"), ("2026-04-15", "2026-04"),
            ("2026-04-15T09:30:00Z", "2026-04"), ("04/2026", "2026-04"), ("Apr 2026", "2026-04"), ("April 2026", "2026-04"),
            ("april, 2026", "2026-04"), ("Sept 2025", "2025-09"), ("May 2026", "2026-05"), ("2026", "2026"),
            ("early 2026", "2026"), ("around 2025", "2025"), (" 2025 ", "2025"),
        ]
        for (raw, want) in cases { XCTAssertEqual(LearnedDate.parse(raw)?.text, want, raw) }
    }

    func testUnknownBlankPlaceholderAndNonsenseAreNil() {
        for raw in ["unknown", "Unknown", "", "  ", "n/a", "?", "<YYYY-MM | YYYY | unknown>", "2026-13", "1850",
                    "2025 or 2026", "April or May 2026", "20260415", "15/04/2026", "a long time ago",
                    String(repeating: "2026 ", count: 20)] {
            XCTAssertNil(LearnedDate.parse(raw), raw)
        }
        XCTAssertNil(LearnedDate.parse(nil))
    }

    func testLabelsAndOrder() throws {
        let april = try XCTUnwrap(LearnedDate.parse("2026-04"))
        let year = try XCTUnwrap(LearnedDate.parse("2026"))
        XCTAssertEqual(april.label, "Apr 2026")
        XCTAssertEqual(year.label, "2026")
        XCTAssertLessThan(year, april, "a year alone could be any month, so it sorts first")
        XCTAssertLessThan(try XCTUnwrap(LearnedDate.parse("2025-12")), year)
    }

    func testTheReplyKeepsEachFactsDate() throws {
        var v = Vault(now: day())
        try v.importReply(reply("Claude", [("Runs a bakery", "2025-03"), ("Owns a bike", "unknown"), ("Plays chess", nil)]),
                          pickedKey: "claude", now: day())
        XCTAssertEqual(v.fact(text: "Runs a bakery")?.since(for: "claude")?.text, "2025-03")
        XCTAssertNil(v.fact(text: "Owns a bike")?.since(for: "claude"))
        XCTAssertNil(v.fact(text: "Plays chess")?.since(for: "claude"))
    }

    func testEachAIKeepsItsOwnDate() throws {
        var v = Vault(now: day())
        try v.importReply(reply("Claude", [("Runs a bakery", "2025-03")]), pickedKey: "claude", now: day())
        try v.importReply(reply("ChatGPT", [("Runs a bakery", "2024")]), pickedKey: "chatgpt", now: day())
        let fact = try XCTUnwrap(v.fact(text: "Runs a bakery"))
        XCTAssertEqual(fact.since(for: "claude")?.text, "2025-03")
        XCTAssertEqual(fact.since(for: "chatgpt")?.text, "2024")
        XCTAssertEqual(fact.earliestSince?.text, "2024")
        XCTAssertNil(fact.since(for: "gemini"))
    }

    func testADateInTheFutureIsDropped() throws {
        var v = Vault(now: day()) // 2026-12-05
        try v.importReply(reply("Claude", [("Runs a bakery", "2027-03"), ("Owns a bike", "2027-01"), ("Plays chess", "2026-12")]),
                          pickedKey: "claude", now: day())
        XCTAssertNil(v.fact(text: "Runs a bakery")?.since(for: "claude"))
        XCTAssertEqual(v.fact(text: "Owns a bike")?.since(for: "claude")?.text, "2027-01", "a month to spare for time zones")
        XCTAssertEqual(v.fact(text: "Plays chess")?.since(for: "claude")?.text, "2026-12")
    }

    func testOtherKeyNamesAndTables() throws {
        let synonyms = #"{"facts":[{"fact":"Runs a bakery","learned":"Mar 2025"},{"fact":"Owns a bike","date":"2024-06-02"}]}"#
        guard case .reply(let parsed) = ReplyParser.read(synonyms) else { return XCTFail("not read") }
        let clean = try Cleanup.clean(parsed)
        XCTAssertEqual(clean.facts.map { $0.since?.text }, ["2025-03", "2024-06"])

        let table = """
        | Fact | Category | When |
        |---|---|---|
        | Runs a bakery | work | 2025-03 |
        | Owns a bike | other | unknown |
        """
        guard case .reply(let rows) = ReplyParser.read(table) else { return XCTFail("table not read") }
        XCTAssertEqual(try Cleanup.clean(rows).facts.map { $0.since?.text }, ["2025-03", nil])
    }

    func testTheTemplateItselfGivesNoDate() throws {
        let json = String(Prompts.master[Prompts.master.firstIndex(of: "{")!...])
        guard case .reply(let parsed) = ReplyParser.read(json) else { return }
        XCTAssertTrue(parsed.facts.allSatisfy { LearnedDate.parse($0.since) == nil })
    }

    func testFilesSavedBeforeSinceStillOpen() throws {
        let old = #"{"importId":"i_1","aiKey":"claude","basis":"stated","source":"past_chats","originalText":"Runs a bakery"}"#
        let source = try JSONDecoder().decode(FactSource.self, from: Data(old.utf8))
        XCTAssertNil(source.since)
        let damaged = #"{"importId":"i_1","aiKey":"claude","basis":"stated","source":"past_chats","originalText":"x","since":"soon"}"#
        XCTAssertNil(try JSONDecoder().decode(FactSource.self, from: Data(damaged.utf8)).since, "a bad date is dropped, not fatal")
    }

    func testTheDateIsSavedAsText() throws {
        let source = FactSource(importId: "i_1", aiKey: "claude", basis: .stated, source: .past_chats, originalText: "x",
                                since: LearnedDate.parse("2025-03"))
        let data = try JSONEncoder().encode(source)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains(#""since":"2025-03""#))
        XCTAssertEqual(try JSONDecoder().decode(FactSource.self, from: data), source)
    }

    func testTidyingUpKeepsBothDates() throws {
        var v = Vault(now: day())
        try v.importReply(reply("Claude", [("Runs a bakery", "2025-03")]), pickedKey: "claude", now: day())
        try v.importReply(reply("ChatGPT", [("Owns a small bakery", "2024-11")]), pickedKey: "chatgpt", now: day())
        let list = v.mergeList()
        try v.applyMerge(reply: #"{"rmc_merge":"0.1","groups":[["f1","f2"]]}"#, list: list, now: day())
        let merged = try XCTUnwrap(v.visibleFacts.first)
        XCTAssertEqual(v.visibleFacts.count, 1)
        XCTAssertEqual(merged.since(for: "claude")?.text, "2025-03")
        XCTAssertEqual(merged.since(for: "chatgpt")?.text, "2024-11")
    }
}

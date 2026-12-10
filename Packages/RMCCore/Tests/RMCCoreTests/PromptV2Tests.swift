import XCTest
@testable import RMCCore

/// The Dec 10 prompt: memory summaries, connected apps and how often a fact came up.
final class PromptV2Tests: XCTestCase {
    func testThePromptAsksForTheNewSources() {
        XCTAssertTrue(Prompts.master.contains("memory summary"))
        XCTAssertTrue(Prompts.master.contains("apps and accounts connected to you"))
        XCTAssertTrue(Prompts.master.contains("connected_apps"))
        XCTAssertTrue(Prompts.master.contains(#""mentions": "<once | a few times | often | unknown>""#))
    }

    func testSourceNamesForSummariesAndConnectedApps() {
        for raw in ["memory summary", "Memory Summary", "summary", "saved info", "Memory.md", "memory_md"] {
            XCTAssertEqual(FieldValues.source(raw), .saved_memory, raw)
        }
        for raw in ["connected_apps", "Connected apps", "linked accounts", "Google apps", "search history", "Gmail", "YouTube",
                    "Personal Intelligence"] {
            XCTAssertEqual(FieldValues.source(raw), .connected_apps, raw)
        }
        XCTAssertEqual(SourceKind.connected_apps.label, "connected apps")
    }

    func testMentions() {
        let cases: [(String, Mentions?)] = [
            ("once", .once), ("Once", .once), ("one-off", .once), ("1", .once), ("a few times", .few), ("a_few_times", .few),
            ("several", .few), ("3 times", .few), ("often", .often), ("Frequently", .often), ("12", .often), ("many times", .often),
            ("unknown", nil), ("", nil), ("<once | a few times | often | unknown>", nil), ("0", nil), ("blue", nil),
        ]
        for (raw, want) in cases { XCTAssertEqual(Mentions.parse(raw), want, raw) }
        XCTAssertLessThan(Mentions.once, Mentions.often)
        XCTAssertEqual(Mentions.few.label, "a few times")
    }

    func testAReplyWithTheNewFields() throws {
        let reply = #"""
        {"rmc":"0.1","ai":"Gemini","memory_access":["saved_memory","connected_apps"],"complete":true,"facts":[
         {"text":"Searches for running shoes","category":"interests","scope":"personal","basis":"inferred","source":"connected_apps","since":"2026-05","mentions":"often"},
         {"text":"Lives near the coast","category":"identity","scope":"personal","basis":"stated","source":"memory summary","since":"unknown","mentions":"once"}]}
        """#
        var v = Vault(now: day())
        try v.importReply(reply, pickedKey: "gemini", now: day())
        let shoes = try XCTUnwrap(v.fact(text: "Searches for running shoes"))
        XCTAssertEqual(shoes.sources.first?.source, .connected_apps)
        XCTAssertEqual(shoes.sources.first?.mentions, .often)
        let coast = try XCTUnwrap(v.fact(text: "Lives near the coast"))
        XCTAssertEqual(coast.sources.first?.source, .saved_memory)
        XCTAssertEqual(coast.sources.first?.mentions, .once)
        XCTAssertEqual(v.imports.last?.memoryAccess, [.saved_memory, .connected_apps])
    }

    func testOldSourcesWithoutMentionsStillOpen() throws {
        let old = #"{"importId":"i_1","aiKey":"claude","basis":"stated","source":"past_chats","originalText":"x","mentions":"lots"}"#
        XCTAssertNil(try JSONDecoder().decode(FactSource.self, from: Data(old.utf8)).mentions)
    }

    func testAMemorySummaryParagraphBecomesOneMemoryPerSentence() {
        let paste = """
        Memory summary
        Sam is a nurse in Leeds who works night shifts. She is training for a half marathon in 2027. Dr. Patel is her GP. She prefers short answers, e.g. bullet points.
        """
        XCTAssertEqual(SettingsPaste.lines(in: paste), [
            "Sam is a nurse in Leeds who works night shifts",
            "She is training for a half marathon in 2027",
            "Dr. Patel is her GP",
            "She prefers short answers, e.g. bullet points",
        ])
    }

    func testOneMemoryPerLineIsUnchanged() {
        XCTAssertEqual(SettingsPaste.lines(in: "• Likes tea.\n• Has a dog named Rex"), ["Likes tea.", "Has a dog named Rex"])
    }
}

import XCTest
@testable import RMCCore

final class MergeTests: XCTestCase {
    private func vault() -> Vault { sampleVault() }

    func testListIsOneLinePerVisibleFactInDisplayOrder() {
        let v = vault()
        let list = v.mergeList()
        // Sensitive facts stay out of a prompt sent to an AI (Codex audit, Dec 11).
        let shared = v.visibleFacts.filter { !SensitiveKind.isSensitive($0) }
        XCTAssertEqual(list.lines.count, shared.count)
        XCTAssertEqual(list.lines.first, "f1: Works in marketing")
        XCTAssertEqual(Set(list.ids.values), Set(shared.map(\.id)))
        let prompt = Prompts.merge(lines: list.lines)
        XCTAssertTrue(prompt.contains("Facts:\nf1: Works in marketing\nf2: Manages a small team\n"))
        XCTAssertFalse(prompt.contains("{{FACTS}}"))
    }

    func testParsesLeniently() throws {
        let text = """
        Sure, here you go:
        ```json
        {
          “rmc_merge”: “0.1”,
          "groups": [["f1", "F2",], [3, "4"], ["f9"], [true, "x"]],
        }
        ```
        """
        XCTAssertEqual(try MergeParser.groups(in: text), [["f1", "f2"], ["f3", "f4"], ["f9"]])
        XCTAssertThrowsError(try MergeParser.groups(in: "no json here")) { XCTAssertEqual($0 as? MergeError, .noJSON) }
        XCTAssertThrowsError(try MergeParser.groups(in: "```\n{\"rmc_merge\": \"0.1\", \"groups\": [[\"f1\"\n```")) {
            XCTAssertEqual($0 as? MergeError, .broken)
        }
    }

    private func id(_ list: MergeList, _ text: String) -> String {
        list.lines.first { $0.hasSuffix(": " + text) }!.components(separatedBy: ":")[0]
    }

    func testMergesIntoMemberWithMostSourcesAndUndoes() throws {
        var v = vault()
        let before = v
        let list = v.mergeList()
        let cooks = id(list, "Cooks on weekends")              // ChatGPT, 1 source
        let enjoys = id(list, "Enjoys cooking on weekends")    // Gemini, 1 source, longer
        let python = id(list, "Comfortable with Python")       // ChatGPT + Gemini, 2 sources
        let team = id(list, "Manages a small team")
        let reply = "{\"rmc_merge\":\"0.1\",\"groups\":[[\"\(enjoys)\",\"\(cooks)\"],[\"\(python)\",\"\(team)\"]]}"
        let result = try v.applyMerge(reply: reply, list: list, now: day(1))
        XCTAssertEqual(result, MergeResult(groups: 2, merged: 2, skippedConflicts: 0))

        let cooking = v.visibleFacts.filter { $0.text.contains("ook") }
        XCTAssertEqual(cooking.map(\.text), ["Cooks on weekends"])          // ties on sources: shortest text wins
        XCTAssertEqual(Set(cooking[0].aiKeys), ["chatgpt", "gemini"])
        XCTAssertNil(v.visibleFacts.first { $0.text == "Manages a small team" })
        let py = v.visibleFacts.first { $0.text == "Comfortable with Python" }!
        XCTAssertEqual(Set(py.aiKeys), ["chatgpt", "gemini", "claude"])
        XCTAssertEqual(v.visibleFacts.count, before.visibleFacts.count - 2)
        XCTAssertTrue(v.canUndoMerge)

        v.undoMerge(now: day(1))
        XCTAssertFalse(v.canUndoMerge)
        XCTAssertEqual(v.facts, before.facts)
    }

    func testSkipsGroupsWithConflictingGrades() throws {
        var v = vault()
        let list = v.mergeList()
        let cooks = id(list, "Cooks on weekends")
        let enjoys = id(list, "Enjoys cooking on weekends")
        v.grade(factId: list.ids[cooks]!, .yes, now: day())
        v.grade(factId: list.ids[enjoys]!, .no, now: day())
        let reply = "{\"rmc_merge\":\"0.1\",\"groups\":[[\"\(cooks)\",\"\(enjoys)\"]]}"
        let before = v.facts
        let result = try v.applyMerge(reply: reply, list: list, now: day(1))
        XCTAssertEqual(result, MergeResult(groups: 0, merged: 0, skippedConflicts: 1))
        XCTAssertEqual(v.facts, before)
        XCTAssertNil(v.mergeUndo)
    }

    func testIgnoresUnknownRepeatedAndHiddenIds() throws {
        var v = vault()
        let list = v.mergeList()
        let a = id(list, "Cooks on weekends"), b = id(list, "Enjoys cooking on weekends")
        let reply = "{\"rmc_merge\":\"0.1\",\"groups\":[[\"\(a)\",\"f999\"],[\"\(a)\",\"\(b)\"],[\"\(b)\",\"\(a)\"]]}"
        let result = try v.applyMerge(reply: reply, list: list, now: day(1))
        XCTAssertEqual(result.groups, 1)
        XCTAssertEqual(result.merged, 1)
    }

    func testCarriesTheOnlyGradeToTheTarget() throws {
        var v = vault()
        let list = v.mergeList()
        let cooks = id(list, "Cooks on weekends"), enjoys = id(list, "Enjoys cooking on weekends")
        v.grade(factId: list.ids[enjoys]!, .yes, now: day())
        try v.applyMerge(reply: "{\"groups\":[[\"\(cooks)\",\"\(enjoys)\"]]}", list: list, now: day(1))
        let kept = v.facts[list.ids[cooks]!]!
        XCTAssertEqual(v.grades[kept.key]?.value, .yes)
    }
}

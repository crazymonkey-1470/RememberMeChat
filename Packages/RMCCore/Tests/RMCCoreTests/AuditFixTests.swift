import XCTest
@testable import RMCCore

/// Fixes for the high-priority findings of the Codex audit of ddd7b18 (Dec 11 2026). Letters and the profile copy are
/// tested with the other letter and profile tests.
final class AuditFixTests: XCTestCase {
    // MARK: Two AIs in one paste

    func testTwoRepliesFromDifferentAIsAreRefused() {
        let paste = "```json\n" + replyJSON("ChatGPT", [TestFact("Works in marketing")]) + "\n```\n\n```json\n"
            + replyJSON("Claude", [TestFact("Learning Spanish")]) + "\n```"
        XCTAssertEqual(ReplyParser.read(paste), .failure(.mixedAIs(["ChatGPT", "Claude"])))
        var v = Vault(now: day())
        XCTAssertThrowsError(try v.importReply(paste, pickedKey: "chatgpt", now: day())) { error in
            XCTAssertEqual(error as? ParseError, .mixedAIs(["ChatGPT", "Claude"]))
        }
        XCTAssertTrue(v.facts.isEmpty, "nothing is added")
        XCTAssertEqual(ReplyParser.mixedMessage(["ChatGPT", "Claude"]),
                       "This paste has replies from ChatGPT and Claude. Add one AI's reply at a time, so each AI only gets its own facts.")
    }

    func testTwoPartsFromTheSameAIStillJoin() throws {
        let paste = "```json\n" + replyJSON("ChatGPT", [TestFact("Works in marketing")], complete: false) + "\n```\n\n```json\n"
            + replyJSON("chatgpt (GPT-5)", [TestFact("Plays chess")]) + "\n```"
        let reply = try ReplyParser.parse(paste)
        XCTAssertEqual(reply.facts.compactMap(\.text), ["Works in marketing", "Plays chess"])
    }

    func testADamagedPasteNamingTwoAIsIsRefused() {
        let paste = #"{"ai":"ChatGPT","facts":[{"text":"Works in marketing","category":"work"} {"ai":"Claude","facts":[{"text":"Learning Spanish","category":"skills"}"#
        XCTAssertEqual(ReplyParser.read(paste), .failure(.mixedAIs(["ChatGPT", "Claude"])))
    }

    // MARK: Never say an AI forgot something it may only have left out

    private func catAndTea() throws -> (Vault, Fact) {
        var v = Vault(now: day())
        try v.importReply(replyJSON("Gemini", [TestFact("Has a cat named Biscuit"), TestFact("Likes green tea")]),
                          pickedKey: "gemini", now: day())
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        return (v, cat)
    }

    func testAPlainListGoesBesideTheOlderReplyAndForgetsNothing() throws {
        var (v, cat) = try catAndTea()
        let p = try Importer.prepare("- Likes green tea\n- Plays chess", pickedKey: "gemini", pickedLabel: "Gemini")
        XCTAssertEqual(p.reply.shape, .plainList)
        XCTAssertFalse(v.replaces(p), "no Replace question")
        XCTAssertTrue(v.keepsOlder(p))
        let result = v.apply(p, now: day(1))
        XCTAssertNil(result.changes)
        XCTAssertNil(v.latestChanges(for: "gemini"), "nothing counted as dropped")
        XCTAssertEqual(v.imports.filter { $0.aiKey == "gemini" }.count, 2, "the older reply stays")
        XCTAssertNotNil(v.fact(text: "Has a cat named Biscuit"))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .asked)
        XCTAssertEqual(v.history?.count, 1, "no dated count from a list that may be short")
    }

    func testACappedReplyGoesBesideTheOlderReplyAndForgetsNothing() throws {
        var (v, cat) = try catAndTea()
        var p = try Importer.prepare(replyJSON("Gemini", [TestFact("Likes green tea")]), pickedKey: "gemini", pickedLabel: "Gemini")
        p.reply.overCap = 40
        XCTAssertFalse(v.replaces(p))
        XCTAssertTrue(v.keepsOlder(p))
        v.apply(p, now: day(1))
        XCTAssertNotNil(v.fact(text: "Has a cat named Biscuit"))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .asked)
    }

    func testADamagedReplyGoesBesideTheOlderReply() throws {
        var (v, cat) = try catAndTea()
        let p = try Importer.prepare(#"{"ai":"Gemini","facts":[{"text":"Likes green tea"},{"text":"Plays chess"} "complete":true"#,
                                     pickedKey: "gemini", pickedLabel: "Gemini")
        XCTAssertEqual(p.reply.shape, .salvaged)
        XCTAssertTrue(p.reply.complete)
        XCTAssertFalse(v.replaces(p))
        v.apply(p, now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .asked)
    }

    func testARewordedFactIsStillReported() throws {
        var (v, cat) = try catAndTea()
        let p = try Importer.prepare(replyJSON("Gemini", [TestFact("Has a cat called Biscuit"), TestFact("Likes green tea")]),
                                     pickedKey: "gemini", pickedLabel: "Gemini")
        XCTAssertTrue(v.replaces(p))
        XCTAssertFalse(v.keepsOlder(p))
        v.apply(p, now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
    }

    func testAWholeReplyWithoutTheFactStillShowsItGone() throws {
        var (v, cat) = try catAndTea()
        try v.importReply(replyJSON("Gemini", [TestFact("Likes green tea")]), pickedKey: "gemini", now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .notReported)
        XCTAssertEqual(v.latestChanges(for: "gemini")?.dropped.map(\.text), ["Has a cat named Biscuit"])
    }

    // MARK: Damaged backups

    private func backup(_ change: (inout [String: Any]) -> Void) throws -> Data {
        var v = sampleVault()
        SamplePerson.applyGradingScenario(to: &v, now: day())
        var top = try JSONSerialization.jsonObject(with: Backup.encode(v, exportedAt: day())) as! [String: Any]
        var vault = top["vault"] as! [String: Any]
        change(&vault)
        top["vault"] = vault
        return try JSONSerialization.data(withJSONObject: top)
    }

    private func firstFact(_ vault: [String: Any]) -> (String, [String: Any]) {
        let facts = vault["facts"] as! [String: Any]
        let id = facts.keys.sorted().first!
        return (id, facts[id] as! [String: Any])
    }

    func testASoundBackupStillRestores() throws {
        XCTAssertNoThrow(try Backup.decode(backup { _ in }))
    }

    func testAFactFiledUnderAnotherIdIsRefused() throws {
        let data = try backup { vault in
            var facts = vault["facts"] as! [String: Any]
            let (id, fact) = firstFact(vault)
            facts[id] = nil
            facts["f_other"] = fact
            vault["facts"] = facts
        }
        XCTAssertThrowsError(try Backup.decode(data)) { XCTAssertEqual($0 as? BackupError, BackupError()) }
    }

    func testAFactWhoseIdDoesntMatchItsKeyIsRefused() throws {
        let data = try backup { vault in
            var facts = vault["facts"] as! [String: Any]
            var (id, fact) = firstFact(vault)
            fact["key"] = "something else entirely"
            facts[id] = fact
            vault["facts"] = facts
        }
        XCTAssertThrowsError(try Backup.decode(data))
    }

    func testTwoFactsWithOneKeyAreRefused() throws {
        let data = try backup { vault in
            var facts = vault["facts"] as! [String: Any]
            let ids = facts.keys.sorted()
            var second = facts[ids[1]] as! [String: Any]
            second["key"] = (facts[ids[0]] as! [String: Any])["key"]
            facts[ids[1]] = second
            vault["facts"] = facts
        }
        XCTAssertThrowsError(try Backup.decode(data))
    }

    func testTwoImportsWithOneIdAreRefused() throws {
        let data = try backup { vault in
            var imports = vault["imports"] as! [[String: Any]]
            imports[1]["id"] = imports[0]["id"]
            vault["imports"] = imports
        }
        XCTAssertThrowsError(try Backup.decode(data))
    }

    func testALowInsertionCounterIsRepaired() throws {
        let restored = try Backup.decode(backup { $0["nextOrder"] = -3 })
        let highest = restored.facts.values.map(\.order).max()!
        XCTAssertEqual(restored.nextOrder, highest + 1)
    }

    // MARK: Delete removes the fact

    func testDeleteTakesTheTextOutOfTheFileAndBackups() throws {
        var v = sampleVault()
        let spanish = v.fact(text: "Learning Spanish")!
        v.grade(factId: spanish.id, .yes, now: day())
        let removed = v.delete(factId: spanish.id, now: day())
        XCTAssertNil(v.grades[spanish.key], "a right mark goes with it")
        for data in [try Backup.encodeVault(v), try Backup.encode(v, exportedAt: day())] {
            XCTAssertFalse(String(decoding: data, as: UTF8.self).lowercased().contains("spanish"))
        }
        v.undoDelete(removed!, now: day())
        XCTAssertEqual(v.fact(text: "Learning Spanish")?.id, spanish.id)
        XCTAssertEqual(v.grades[spanish.key]?.value, .yes)
    }

    func testFactsAnOlderVersionHidWhenDeletedArePurged() throws {
        var v = sampleVault()
        let spanish = v.fact(text: "Learning Spanish")!
        v.facts[spanish.id]!.deleted = true
        let backup = String(decoding: try Backup.encode(v, exportedAt: day()), as: UTF8.self)
        XCTAssertFalse(backup.contains("Learning Spanish"), "never exported")
        XCTAssertEqual(v.purgeDeleted(), 1)
        XCTAssertNil(v.facts[spanish.id])
    }

    // MARK: Tidy up leaves sensitive facts out

    func testTheTidyUpPromptLeavesOutSensitiveFacts() throws {
        var v = Vault(now: day())
        try v.importReply(replyJSON("ChatGPT", [TestFact("Lives in Austin"), TestFact("Has asthma", category: "health"),
                                                TestFact("Likes tea"), TestFact("Enjoys green tea")]),
                          pickedKey: "chatgpt", now: day())
        let prompt = Prompts.merge(lines: v.mergeList().lines)
        XCTAssertFalse(prompt.contains("Austin"))
        XCTAssertFalse(prompt.contains("asthma"))
        XCTAssertTrue(prompt.contains("Likes tea"))
        XCTAssertEqual(v.sensitiveLeftOutOfMerge, 2)
    }

    // MARK: Undoing a merge never erases later work

    func testALaterEditEndsTheChanceToUndoAMerge() throws {
        var v = sampleVault()
        let list = v.mergeList()
        let ids = Array(list.ids.keys.sorted().prefix(2))
        try v.applyMerge(reply: "{\"groups\":[[\"\(ids[0])\",\"\(ids[1])\"]]}", list: list, now: day(1))
        XCTAssertTrue(v.canUndoMerge)
        v.edit(factId: v.visibleFacts[0].id, text: "Something I fixed", now: day(1))
        XCTAssertFalse(v.canUndoMerge)
    }

    func testUndoTakesAwayTheGradeAMergeCopied() throws {
        var v = sampleVault()
        let list = v.mergeList()
        let short = { (text: String) in list.lines.first { $0.hasSuffix(": " + text) }!.components(separatedBy: ":")[0] }
        let cooks = short("Cooks on weekends"), enjoys = short("Enjoys cooking on weekends")
        v.grade(factId: list.ids[enjoys]!, .yes, now: day())
        let target = v.facts[list.ids[cooks]!]!
        try v.applyMerge(reply: "{\"groups\":[[\"\(cooks)\",\"\(enjoys)\"]]}", list: list, now: day(1))
        XCTAssertEqual(v.grades[target.key]?.value, .yes)
        v.undoMerge(now: day(1))
        XCTAssertNil(v.grades[target.key], "it was never graded")
        XCTAssertEqual(v.grades[v.facts[list.ids[enjoys]!]!.key]?.value, .yes)
    }

    // MARK: A request quotes the AI's own words

    func testARequestQuotesTheAIsWordingNotAnEdit() throws {
        var v = sampleVault()
        let spanish = v.fact(text: "Learning Spanish")!
        v.edit(factId: spanish.id, text: "Fluent in Spanish", now: day())
        let ai = spanish.sources[0].aiKey
        let j = JurisdictionRegistry.shared.resolve(id: "us-nj")
        let letter = RequestText.letter(vault: v, aiKey: ai, kinds: [.delete], jurisdiction: j, name: "Sam", email: "sam@example.com",
                                        factKeys: [spanish.key], timeZone: utc)
        XCTAssertTrue(letter.body.contains("Learning Spanish"))
        XCTAssertFalse(letter.body.contains("Fluent"))
        XCTAssertEqual(v.reportedText(of: v.facts[spanish.id]!, by: ai), "Learning Spanish")
    }

    // MARK: What changed agrees with the forget tracker

    func testAnUntickedOrRewordedFactIsntCalledDropped() throws {
        var (v, cat) = try catAndTea()
        var p = try Importer.prepare(replyJSON("Gemini", [TestFact("Has a cat named Biscuit"), TestFact("Likes green tea")]),
                                     pickedKey: "gemini", pickedLabel: "Gemini")
        p.reply.facts.removeAll { $0.text == "Has a cat named Biscuit" }
        p.untickedKeys = [cat.key]
        v.apply(p, now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
        XCTAssertEqual(v.latestChanges(for: "gemini")?.dropped, [], "the reply had it; the person left it out")

        try v.importReply(replyJSON("Gemini", [TestFact("Has a cat called Biscuit"), TestFact("Likes green tea")]),
                          pickedKey: "gemini", now: day(2))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
        XCTAssertEqual(v.latestChanges(for: "gemini")?.dropped, [], "said again in other words")
    }
}

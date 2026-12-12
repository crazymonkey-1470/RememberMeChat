import XCTest
@testable import RMCCore

final class VaultTests: XCTestCase {
    func testSample() {
        let v = sampleVault()
        XCTAssertEqual(v.facts.count, 13)
        XCTAssertEqual(v.visibleFacts.count, 13)
        let categories = Set(v.visibleFacts.map(\.category))
        XCTAssertEqual(categories, [.work, .skills, .goals, .preferences, .people, .interests, .other])
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Prefers short, direct answers")!), ["chatgpt", "claude", "gemini"])
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Training for a half marathon")!), ["chatgpt", "claude"])
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Comfortable with Python")!), ["chatgpt", "gemini"])
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Follows AI news")!), ["claude", "gemini"])
        XCTAssertNotNil(v.fact(text: "Cooks on weekends"))
        XCTAssertNotNil(v.fact(text: "Enjoys cooking on weekends"))
        XCTAssertEqual(v.summaryLine(), "13 facts from 3 AIs")
        XCTAssertEqual(v.summaryLine(filter: "claude"), "Claude knows 6 of 13 facts")
        // The map's tiles show the same numbers as the line VoiceOver reads.
        // No "in common" on the map (Andrew, Dec 11): reworded facts don't join, so it read 1.
        XCTAssertEqual(v.summaryStats(), [SummaryStat(value: 13, label: "facts"), SummaryStat(value: 3, label: "AIs")])
        XCTAssertEqual(v.summaryStats(filter: "claude"), [SummaryStat(value: 6, label: "known by Claude"),
                                                          SummaryStat(value: 13, label: "facts in all")])
        XCTAssertEqual(v.importedAIs, ["chatgpt", "claude", "gemini"])
        XCTAssertEqual(v.aiNames(of: v.fact(text: "Training for a half marathon")!), "ChatGPT · Claude")
        // The first-imported text is shown.
        XCTAssertEqual(v.facts["f_1cb3pao"]?.text, "Prefers short, direct answers")
        // Display states.
        XCTAssertEqual(v.displayState(of: v.fact(text: "Works in marketing")!), .guessed)
        XCTAssertEqual(v.displayState(of: v.fact(text: "Manages a small team")!), .told)
    }

    func testSamplePersonMatchesFixtures() {
        let a = SamplePerson.vault(now: day())
        let b = sampleVault()
        XCTAssertEqual(a.facts.count, b.facts.count)
        XCTAssertEqual(Set(a.facts.keys), Set(b.facts.keys))
        for (key, text) in SamplePerson.replies() { XCTAssertEqual(text, Fixture.text("\(key).json")) }
    }

    func testBrokenReplyMergesWithClaude() throws {
        var v = Vault(now: day())
        try v.importReply(Fixture.text("claude.json"), pickedKey: "claude", now: day())
        let result = try v.importReply(Fixture.text("broken-reply.txt"), pickedKey: "copilot", now: day())
        XCTAssertEqual(result.aiKey, "copilot")
        XCTAssertEqual(result.skippedSecrets, 1)
        XCTAssertEqual(result.factCount, 3)
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Manages a small team")!), ["claude", "copilot"])
    }

    func testMultiPartImport() throws {
        var v = sampleVault()
        let r1 = try v.importReply(Fixture.text("grok-part1.json"), pickedKey: "grok", now: day())
        XCTAssertFalse(r1.complete)
        XCTAssertEqual(v.importPlan(for: "grok"), .continuePart)
        let r2 = try v.importReply(Fixture.text("grok-part2.json"), pickedKey: "grok", now: day())
        XCTAssertEqual(r2.plan, .continuePart)
        XCTAssertTrue(r2.complete)
        XCTAssertEqual(v.imports.filter { $0.aiKey == "grok" }.count, 1)
        let grokImport = v.latestImport(for: "grok")!
        XCTAssertTrue(grokImport.complete)
        XCTAssertEqual(v.facts.values.filter { $0.sources.contains { $0.importId == grokImport.id } }.count, 4)
        XCTAssertEqual(v.aiKeys(of: v.fact(text: "Training for a half marathon")!).count, 3)
        XCTAssertFalse(v.profileText(date: day(), timeZone: utc).contains("migraines"))
        XCTAssertEqual(v.importPlan(for: "grok"), .replace)
    }

    func testAIMismatch() throws {
        var v = Vault(now: day())
        let r = try v.importReply(Fixture.text("claude.json"), pickedKey: "chatgpt", pickedLabel: "ChatGPT", now: day())
        XCTAssertEqual(r.aiKey, "claude")
        XCTAssertEqual(r.mismatchNote, "This reply says it's from Claude, not ChatGPT, so it was added as Claude.")
        XCTAssertEqual(v.importedAIs, ["claude"])
        // Missing ai uses the picked one.
        let r2 = try v.importReply(#"{"facts":[{"text":"Likes tea"}]}"#, pickedKey: "grok", now: day())
        XCTAssertEqual(r2.aiKey, "grok")
        XCTAssertNil(r2.mismatchNote)
    }

    func testOtherAI() throws {
        var v = Vault(now: day())
        let r = try v.importReply(#"{"ai":"Le Chat","facts":[{"text":"Likes tea"}]}"#, pickedKey: "other:mistral", pickedLabel: "Mistral", now: day())
        XCTAssertEqual(r.aiKey, "other:mistral")
        XCTAssertEqual(v.label(for: "other:mistral"), "Mistral")
        XCTAssertEqual(v.company(for: "other:mistral"), "Mistral")
    }

    func testReimportKeepsGradesAndKeptByYou() throws {
        var v = sampleVault()
        let marketing = v.fact(text: "Works in marketing")!
        let cat = v.fact(text: "Has a cat named Biscuit")!
        let python = v.fact(text: "Comfortable with Python")!
        v.grade(factId: marketing.id, .no, now: day())
        v.grade(factId: cat.id, .yes, now: day())
        XCTAssertEqual(v.importPlan(for: "gemini"), .replace)
        try v.importReply(Fixture.text("gemini-after-forget.json"), pickedKey: "gemini", now: day(1))
        // The cat is graded yes, so it stays as "Kept by you".
        XCTAssertEqual(v.facts[cat.id]?.keptByYou, true)
        XCTAssertEqual(v.facts[cat.id]?.sources.count, 0)
        XCTAssertEqual(v.imports.filter { $0.aiKey == "gemini" }.count, 1)
        XCTAssertEqual(v.aiKeys(of: v.facts[python.id]!), ["chatgpt", "gemini"])
        // Re-import ChatGPT: the "Not me" grade survives and the fact stays hidden.
        try v.importReply(Fixture.text("chatgpt.json"), pickedKey: "chatgpt", now: day(2))
        XCTAssertEqual(v.grades[marketing.key]?.value, .no)
        XCTAssertFalse(v.visibleFacts.contains { $0.id == marketing.id })
        XCTAssertEqual(v.summaryLine(), "12 facts from 3 AIs")
        // Re-importing Gemini with the cat again clears "Kept by you".
        try v.importReply(Fixture.text("gemini.json"), pickedKey: "gemini", now: day(3))
        XCTAssertEqual(v.facts[cat.id]?.keptByYou, false)
    }

    func testReimportRemovesUngradedOrphansAndKeepsEdited() throws {
        var v = sampleVault()
        let cat = v.fact(text: "Has a cat named Biscuit")!
        try v.importReply(Fixture.text("gemini-after-forget.json"), pickedKey: "gemini", now: day(1))
        XCTAssertNil(v.facts[cat.id])
        var v2 = sampleVault()
        v2.edit(factId: cat.id, text: "Has a cat named Biscuit the Second", now: day())
        try v2.importReply(Fixture.text("gemini-after-forget.json"), pickedKey: "gemini", now: day(1))
        XCTAssertEqual(v2.facts[cat.id]?.keptByYou, true)
    }

    func testDeleteAndUndo() {
        var v = sampleVault()
        let f = v.fact(text: "Learning Spanish")!
        let removed = v.delete(factId: f.id, now: day())
        XCTAssertNil(v.facts[f.id], "gone, not hidden")
        XCTAssertEqual(v.visibleFacts.count, 12)
        XCTAssertEqual(v.summaryLine(filter: "claude"), "Claude knows 5 of 12 facts")
        v.undoDelete(removed!, now: day())
        XCTAssertEqual(v.visibleFacts.count, 13)
        XCTAssertEqual(v.facts[f.id], f)
    }

    func testDeletedFactComesBackOnImportUnlessGradedNo() throws {
        var v = sampleVault()
        let spanish = v.fact(text: "Learning Spanish")!
        let news = v.fact(text: "Follows AI news")!
        // A deleted fact is removed, so it can only be graded before. A "Not me" mark outlives it.
        v.grade(factId: news.id, .no, now: day())
        v.delete(factId: spanish.id, now: day())
        v.delete(factId: news.id, now: day())
        try v.importReply(Fixture.text("claude.json"), pickedKey: "claude", now: day(1))
        XCTAssertEqual(v.facts[spanish.id].map(v.isVisible), true)
        XCTAssertEqual(v.facts[news.id].map(v.isVisible), false)
    }

    func testEditAndMove() {
        var v = sampleVault()
        let f = v.fact(text: "Learning Spanish")!
        v.edit(factId: f.id, text: "  Learning   Spanish and Italian ", now: day())
        XCTAssertEqual(v.facts[f.id]?.text, "Learning Spanish and Italian")
        XCTAssertEqual(v.facts[f.id]?.edited, true)
        XCTAssertEqual(v.facts[f.id]?.key, f.key)
        v.move(factId: f.id, to: .interests, now: day())
        XCTAssertEqual(v.facts[f.id]?.category, .interests)
        v.edit(factId: f.id, text: "   ", now: day())
        XCTAssertEqual(v.facts[f.id]?.text, "Learning Spanish and Italian")
    }

    func testFirstCategoryWins() throws {
        var v = Vault(now: day())
        try v.importReply(#"{"ai":"ChatGPT","facts":[{"text":"Likes tea","category":"preferences"}]}"#, pickedKey: "chatgpt", now: day())
        try v.importReply(#"{"ai":"Claude","facts":[{"text":"likes tea.","category":"interests"}]}"#, pickedKey: "claude", now: day())
        XCTAssertEqual(v.facts.values.first?.category, .preferences)
        XCTAssertEqual(v.facts.count, 1)
    }

    /// Dec 12 (Andrew): on the map, "Sensitive Info" takes Projects' place with the sensitive topics (People, Values,
    /// Health) and sensitive words under any topic; project facts show under Work. So every topic fits, with no "More".
    func testMapGroupsPutSensitiveFactsInSensitiveInfoAndProjectsUnderWork() throws {
        var v = Vault(now: day())
        let facts = Category.allCases.enumerated().flatMap { i, c in
            (0...i).map { #"{"text":"Fact \#(c.rawValue) \#($0)","category":"\#(c.rawValue)","basis":"stated"}"# }
        }.joined(separator: ",")
        try v.importReply("{\"ai\":\"Claude\",\"facts\":[\(facts)]}", pickedKey: "claude", now: day())
        let groups = v.mapGroups()
        XCTAssertEqual(groups.map(\.id), ["identity", "work", "skills", "sensitive", "goals", "preferences", "interests", "other"])
        XCTAssertEqual(groups.map(\.facts.count), [1, 2 + 4, 3, 7 + 9 + 10, 5, 6, 8, 11])
        XCTAssertEqual(groups[1].categories, [.work, .projects])
        XCTAssertEqual(groups[3].title, "Sensitive Info")
        XCTAssertEqual(groups[3].categories, [.people, .values, .health])
        XCTAssertEqual(groups.map(\.facts.count).reduce(0, +), v.visibleFacts.count)
        // The same facts as the Sensitive things page.
        XCTAssertEqual(Set(groups[3].facts.map(\.id)), Set(v.sensitiveGroups().flatMap(\.facts).map(\.id)))
        // The profile's list keeps every topic.
        XCTAssertEqual(v.topicGroups().map(\.id), Category.allCases.map(\.rawValue))
        XCTAssertEqual(sampleVault().mapGroups().map(\.id), ["work", "skills", "sensitive", "goals", "preferences", "interests", "other"])
    }

    /// A fact with sensitive words under another topic moves to Sensitive Info on the map, and only on the map.
    func testSensitiveWordsMoveAFactToSensitiveInfoOnTheMapOnly() throws {
        var v = Vault(now: day())
        try v.importReply(#"{"ai":"Claude","facts":[{"text":"Building a budgeting app","category":"projects","basis":"stated"},{"text":"Works as a nurse at a hospital","category":"work","basis":"stated"},{"text":"Has a sister in Ohio","category":"people","basis":"inferred"},{"text":"Writes Swift","category":"skills","basis":"stated"}]}"#, pickedKey: "claude", now: day())
        let map = v.mapGroups()
        XCTAssertEqual(map.map(\.id), ["work", "skills", "sensitive"])
        XCTAssertEqual(map.map { $0.facts.map(\.text) }, [["Building a budgeting app"], ["Writes Swift"],
                                                          ["Works as a nurse at a hospital", "Has a sister in Ohio"]])
        XCTAssertEqual(map[0].categories, [.projects])
        XCTAssertEqual(map[2].categories, [.work, .people])
        XCTAssertEqual(v.sensitiveCount, 2)
        XCTAssertEqual(v.topicGroups().map(\.id), ["work", "skills", "projects", "people"])
        XCTAssertEqual(v.topicGroups()[0].facts.map(\.text), ["Works as a nurse at a hospital"])
        // The map as of a month uses the same rule.
        let first = try XCTUnwrap(v.visibleFacts.first { $0.text == "Has a sister in Ohio" })
        XCTAssertEqual(v.mapGroups(facts: [first]).map(\.id), ["sensitive"])
    }

    func testGradeDeckOrder() {
        let v = sampleVault()
        let deck = v.gradeDeck()
        XCTAssertEqual(deck.count, 13)
        // Sensitive facts come first (Stage1Tests); after them, guessed before told.
        let rest = deck.drop { $0.category.isSensitive }
        let guessed = rest.prefix { v.displayState(of: $0) == .guessed }
        XCTAssertEqual(guessed.count, 5)
        // Rotates through AIs: the first guessed facts come from different AIs.
        XCTAssertEqual(guessed.prefix(3).map { v.aiKeys(of: $0).first! }, ["chatgpt", "claude", "gemini"])
    }
}

final class ForgetTests: XCTestCase {
    func testNotReportedAfterForgetAndRemoved() throws {
        var v = sampleVault()
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .asked)
        try v.importReply(Fixture.text("gemini-after-forget.json"), pickedKey: "gemini", now: day(3))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .notReported)
        XCTAssertEqual(ForgetText.status(.notReported, ai: "Gemini"), "No longer reported by Gemini")
        XCTAssertNil(v.facts[cat.id])
        let list = v.forgetList()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].text, "Has a cat named Biscuit")
        XCTAssertNil(list[0].factId)
        XCTAssertTrue(v.stillReportedCounts().isEmpty)
    }

    func testStillReportedTriggersNudge() throws {
        var v = sampleVault()
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        try v.importReply(Fixture.text("gemini.json"), pickedKey: "gemini", now: day(3))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
        XCTAssertEqual(ForgetText.status(.stillReported, ai: "Gemini"), "Still reported by Gemini")
        let nudges = Nudges.current(vault: v, now: day(3), isSample: true)
        XCTAssertEqual(nudges.map(\.text), ["Gemini still reports 1 thing you asked it to forget."])
    }

    func testIncompleteImportNeverChangesStatus() throws {
        var v = sampleVault()
        let marathon = v.fact(text: "Training for a half marathon")!
        try v.importReply(Fixture.text("grok-part1.json"), pickedKey: "grok", now: day())
        v.askToForget(aiKey: "grok", factIds: [marathon.id], now: day())
        // Part 1 is incomplete; another incomplete part doesn't change anything either.
        try v.importReply(Fixture.text("grok-part1.json"), pickedKey: "grok", now: day())
        XCTAssertEqual(v.forgetStatus(factKey: marathon.key, aiKey: "grok"), .asked)
        try v.importReply(Fixture.text("grok-part2.json"), pickedKey: "grok", now: day())
        XCTAssertEqual(v.forgetStatus(factKey: marathon.key, aiKey: "grok"), .stillReported)
    }

    func testChecklistTicksPersist() throws {
        var v = sampleVault()
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        v.setForgetChecklist(aiKey: "gemini", step: "memory", ticked: true, now: day())
        XCTAssertTrue(v.forgetChecklist(aiKey: "gemini", step: "memory"))
        XCTAssertFalse(v.forgetChecklist(aiKey: "gemini", step: "chats"))
        let data = try Backup.encode(v, exportedAt: day())
        let restored = try Backup.decode(data)
        XCTAssertTrue(restored.forgetChecklist(aiKey: "gemini", step: "memory"))
    }

    func testForgetPrompt() {
        let text = Prompts.forget(facts: ["Has a cat named Biscuit", "Works in marketing"])
        XCTAssertTrue(text.contains("\n\n• Has a cat named Biscuit\n• Works in marketing\n\n"))
        XCTAssertFalse(text.contains("{{FACTS}}"))
    }
}

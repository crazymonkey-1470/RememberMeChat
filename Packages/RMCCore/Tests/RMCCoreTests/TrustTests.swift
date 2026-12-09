import XCTest
@testable import RMCCore

/// The trust fixes (docs/AUDIT-OVERNIGHT-REPORT.md, fix/trust). Each test failed before its fix.
final class TrustTests: XCTestCase {
    private func reply(_ ai: String, _ facts: [String], complete: Bool = true) -> String {
        let list = facts.map { #"{"text":"\#($0)","basis":"stated","category":"other"}"# }.joined(separator: ",")
        return "{\"ai\":\"\(ai)\",\"complete\":\(complete),\"facts\":[\(list)]}"
    }

    /// What Review hands over when the person unticks `text`.
    private func reviewed(_ paste: String, unticking text: String, key: String) throws -> PreparedImport {
        var p = try Importer.prepare(paste, pickedKey: key, pickedLabel: ServiceRegistry.shared.label(for: key))
        p.reply.facts.removeAll { $0.text == text }
        return p
    }

    private func saved(_ vault: Vault) throws -> [String] {
        [try Backup.encodeVault(vault), try Backup.encode(vault, exportedAt: day())].map { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: 2a Review is the save boundary

    func testAnUntickedFactIsNeverSavedOrBackedUp() throws {
        var v = Vault(now: day())
        v.apply(try reviewed(reply("ChatGPT", ["Likes green tea", "Keeps falcons on weekends"]),
                             unticking: "Keeps falcons on weekends", key: "chatgpt"), now: day())
        v.apply(try SettingsPaste.prepare("Saved memories\nLikes green tea\nManage", aiKey: "chatgpt", aiLabel: "ChatGPT"),
                now: day())
        for text in try saved(v) {
            XCTAssertTrue(text.contains("Likes green tea"))
            XCTAssertFalse(text.contains("falcons"))
            XCTAssertFalse(text.contains("Saved memories"))
            XCTAssertFalse(text.contains("rawText"))
        }
    }

    func testOldVaultsAndBackupsLoseTheirStoredPastes() throws {
        var v = Vault(now: day())
        try v.importReply(reply("ChatGPT", ["Likes green tea"]), pickedKey: "chatgpt", now: day())
        // A vault saved before this fix: the import kept the whole paste, unticked facts and all.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Backup.encodeVault(v)) as? [String: Any])
        var imports = try XCTUnwrap(json["imports"] as? [[String: Any]])
        imports[0]["rawText"] = "Likes green tea. Keeps falcons on weekends."
        json["imports"] = imports
        let old = try JSONSerialization.data(withJSONObject: json)
        let backup = try JSONSerialization.data(withJSONObject: ["rmc_backup": 1, "exportedAt": "2026-12-05T12:00:00Z",
                                                                 "vault": json])

        XCTAssertTrue(Backup.hasStoredPastes(old))
        XCTAssertFalse(Backup.hasStoredPastes(try Backup.encodeVault(v)))
        let loaded = try Backup.decodeVault(old)
        XCTAssertEqual(loaded.facts.count, 1, "the old vault still loads")
        for text in try saved(loaded) { XCTAssertFalse(text.contains("falcons")) }
        for text in try saved(Backup.decode(backup)) { XCTAssertFalse(text.contains("falcons")) }
    }

    // MARK: 2b A new reply in parts replaces the old one only once it's complete

    func testPartOneRemovesNothingUntilTheReplyIsComplete() throws {
        var v = Vault(now: day())
        try v.importReply(reply("Grok", ["Lives in Newark", "Has a dog", "Likes jazz"]), pickedKey: "grok", now: day())
        v.grade(factId: v.fact(text: "Has a dog")!.id, .yes, now: day())
        XCTAssertEqual(v.importPlan(for: "grok"), .replace)

        let part1 = try v.importReply(reply("Grok", ["Lives in Newark", "Runs marathons"], complete: false), pickedKey: "grok", now: day(1))
        XCTAssertEqual(part1.plan, .replace)
        // Nothing from the old reply has gone yet.
        for text in ["Lives in Newark", "Has a dog", "Likes jazz", "Runs marathons"] {
            XCTAssertEqual(v.fact(text: text)?.isReported(by: "grok"), true, text)
        }
        XCTAssertEqual(v.importPlan(for: "grok"), .continuePart)

        let part2 = try v.importReply(reply("Grok", ["Works at a bank"]), pickedKey: "grok", now: day(1))
        XCTAssertEqual(part2.plan, .continuePart)
        // Now the swap: the old reply's facts that the new one doesn't report go (or stay as kept, if graded right).
        XCTAssertNil(v.fact(text: "Likes jazz"))
        XCTAssertEqual(v.fact(text: "Has a dog")?.keptByYou, true)
        XCTAssertEqual(v.fact(text: "Has a dog")?.sources.count, 0)
        XCTAssertEqual(Set(v.facts(reportedBy: "grok").map(\.text)), ["Lives in Newark", "Runs marathons", "Works at a bank"])
        XCTAssertEqual(v.fact(text: "Lives in Newark")?.sources.count, 1)
        XCTAssertEqual(v.imports.filter { $0.aiKey == "grok" }.count, 1)
        XCTAssertEqual(v.importPlan(for: "grok"), .replace)
    }

    // MARK: 2c One counting rule

    func testNotInSettingsCountsEachFactOnce() throws {
        var v = Vault(now: day())
        try v.importReply(reply("ChatGPT", ["Keeps falcons on weekends", "Lives in Newark"]), pickedKey: "chatgpt", now: day())
        try v.importReply(reply("Claude", ["Keeps falcons on weekends", "Works at a bank"]), pickedKey: "claude", now: day())
        v.apply(try SettingsPaste.prepare("Lives in Newark", aiKey: "chatgpt", aiLabel: "ChatGPT"), now: day())
        v.apply(try SettingsPaste.prepare("Works at a bank", aiKey: "claude", aiLabel: "Claude"), now: day())
        let r = v.results()
        XCTAssertEqual(r.knows, 3)
        XCTAssertEqual(r.perAI.map(\.notInSettings), [1, 1])
        XCTAssertEqual(r.notInSettings, 1, "two AIs, one fact")
        XCTAssertEqual(ResultsCardData.make(from: v).lines, ["1 isn't in their settings."])
    }

    func testOutOfDateIsCountedApartFromWrong() throws {
        var v = Vault(now: day())
        try v.importReply(reply("ChatGPT", ["Lives in Newark", "Works at a bank", "Has a dog"]), pickedKey: "chatgpt", now: day())
        v.grade(factId: v.fact(text: "Lives in Newark")!.id, .no, now: day())
        v.grade(factId: v.fact(text: "Works at a bank")!.id, .outdated, now: day())
        let r = v.results()
        XCTAssertEqual(r.wrong, 1)
        XCTAssertEqual(r.perAI.first?.wrong, 1)
        XCTAssertEqual(r.perAI.first?.line, "3 things · 1 wrong · 1 out of date")
        XCTAssertEqual(ResultsCardData.make(from: v).lines, ["1 is wrong.", "1 is out of date."])
    }

    // MARK: 2d The forget tracker

    func testNotReportedIsCheckedAgainAndCanComeBack() throws {
        var v = Vault(now: day())
        try v.importReply(reply("Gemini", ["Has a cat named Biscuit", "Likes green tea"]), pickedKey: "gemini", now: day())
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        try v.importReply(reply("Gemini", ["Likes green tea"]), pickedKey: "gemini", now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .notReported)

        try v.importReply(reply("Gemini", ["Has a cat named Biscuit", "Likes green tea"]), pickedKey: "gemini", now: day(2))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini")?.rawValue, "cameBack")
        XCTAssertEqual(v.stillReportedCounts().first?.count, 1)
        XCTAssertEqual(ForgetText.status(.cameBack, ai: "Gemini"), "Came back: reported again by Gemini")
        XCTAssertEqual(TransparencyReportData.make(from: v, now: day(2), timeZone: utc).forgetStillReported, 1)

        try v.importReply(reply("Gemini", ["Likes green tea"]), pickedKey: "gemini", now: day(3))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .notReported)
    }

    /// Unticking a fact keeps it off the map; it doesn't mean the AI stopped reporting it. Fails to compile before the
    /// fix: there was no way to pass the unticked facts in.
    func testUntickingAFactYouAskedToForgetDoesntMarkItGone() throws {
        var v = Vault(now: day())
        let both = reply("Gemini", ["Has a cat named Biscuit", "Likes green tea"])
        try v.importReply(both, pickedKey: "gemini", now: day())
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        v.delete(factId: cat.id, now: day())

        var p = try reviewed(both, unticking: "Has a cat named Biscuit", key: "gemini")
        p.untickedKeys = [cat.key]
        v.apply(p, now: day(1))
        XCTAssertEqual(v.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
        XCTAssertNil(v.fact(withKey: cat.key), "unticked, so it isn't added back")
        // The unticked keys are never saved.
        let key = String(decoding: try JSONEncoder().encode(cat.key), as: UTF8.self)
        for text in try saved(v) { XCTAssertEqual(text.components(separatedBy: key).count - 1, 1, "only as the forget request's key") }
    }

    // MARK: 2g Paste size

    /// The largest reply in the real-world corpus, in bytes.
    private func largestRealWorldReply() throws -> Int {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let dir = [base.appendingPathComponent("Fixtures/realworld"), base.appendingPathComponent("realworld")]
            .first { FileManager.default.fileExists(atPath: $0.path) }
        let files = try FileManager.default.contentsOfDirectory(at: XCTUnwrap(dir), includingPropertiesForKeys: nil)
        return try files.filter { $0.pathExtension == "txt" }.map { try Data(contentsOf: $0).count }.max() ?? 0
    }

    func testAPasteOverTenTimesTheLargestRealReplyIsntRead() throws {
        let limit = 10 * (try largestRealWorldReply())
        XCTAssertGreaterThan(limit, 1_000_000)
        let over = Fixture.text("chatgpt.json") + String(repeating: " ", count: limit)
        let start = Date()
        if case .reply = ReplyParser.read(over) { XCTFail("a paste over the limit was read") }
        if case .ok = Importer.read(over, pickedKey: "chatgpt", pickedLabel: "ChatGPT") { XCTFail("a paste over the limit was imported") }
        XCTAssertLessThan(Date().timeIntervalSince(start), 1, "refused before reading, so it's quick")
    }

    func testThePasteLimitIsTenTimesTheLargestRealReplyEverywhereAPasteIsRead() throws {
        XCTAssertEqual(ReplyParser.maxBytes, 10 * (try largestRealWorldReply()))
        let over = String(repeating: "Likes green tea\n", count: ReplyParser.maxBytes / 16 + 1)
        XCTAssertTrue(ReplyParser.isTooLong(over))
        XCTAssertEqual(ReplyParser.read(over), .failure(.tooLong))
        XCTAssertThrowsError(try SettingsPaste.prepare(over, aiKey: "chatgpt", aiLabel: "ChatGPT")) { XCTAssertEqual($0 as? ParseError, .tooLong) }
        XCTAssertThrowsError(try MergeParser.groups(in: over)) { XCTAssertEqual($0 as? MergeError, .tooLong) }
        // Just under the limit is still read.
        let under = Fixture.text("chatgpt.json") + String(repeating: " ", count: ReplyParser.maxBytes - 2_000)
        XCTAssertFalse(ReplyParser.isTooLong(under))
        if case .failure(let error) = ReplyParser.read(under) { XCTFail("\(error)") }
        XCTAssertEqual(ReplyParser.tooLongMessage(ai: "ChatGPT"),
                       "That paste is too long to be one reply (the limit is about 3.9 MB). Copy only the code block from ChatGPT, not the whole chat, and paste it here.")
    }

    // MARK: 2j Legal data

    func testIowaHasItsOwnDeadlineAndAppeal() throws {
        let reg = JurisdictionRegistry.shared
        let iowa = reg.resolve(id: "us-ia")
        XCTAssertEqual(iowa.id, "us-ia")
        XCTAssertEqual(iowa.rules.deadline.days, 90)
        XCTAssertEqual(iowa.rules.deadline.extensionDays, 45)
        XCTAssertTrue(iowa.appealAvailable)
        XCTAssertEqual(iowa.place, "Iowa")
        XCTAssertEqual(iowa.deadlineLine, "The Iowa Consumer Data Protection Act gives you 90 days to respond.")
        let sent = date("2026-12-05")
        let due = Deadlines.due(sentAt: sent, jurisdiction: iowa, timeZone: utc)
        XCTAssertEqual(DateText.ymd(due, timeZone: utc), "2027-03-05")
        XCTAssertEqual(DateText.ymd(Deadlines.extended(due: due, jurisdiction: iowa, timeZone: utc), timeZone: utc), "2027-04-19")
        XCTAssertEqual(iowa.rules.sources, ["https://www.legis.iowa.gov/docs/code/715D.3.pdf"])
        // A setting saved before Iowa had its own entry gets Iowa's rules, not the 45-day default.
        XCTAssertEqual(reg.resolve(id: "us-state", state: "Iowa").id, "us-ia")
        XCTAssertFalse(reg.usStates.contains("Iowa"))
    }

    func testUtahHasItsOwnDeadlineAndNoAppeal() throws {
        let reg = JurisdictionRegistry.shared
        let utah = reg.resolve(id: "us-ut")
        XCTAssertEqual(utah.rules.deadline.days, 45)
        XCTAssertEqual(utah.rules.deadline.extensionDays, 45)
        XCTAssertFalse(utah.appealAvailable)
        XCTAssertEqual(utah.place, "Utah")
        XCTAssertEqual(utah.rules.sources, ["https://le.utah.gov/xcode/Title13/Chapter61/13-61-S203.html"])
        XCTAssertEqual(reg.resolve(id: "us-state", state: "Utah").id, "us-ut")
        XCTAssertFalse(reg.usStates.contains("Utah"))
        XCTAssertTrue(reg.usStates.contains("Texas"))
    }

    func testNewJerseyCitesTheStatuteAndItsAmendment() throws {
        let nj = try XCTUnwrap(JurisdictionRegistry.shared.jurisdiction("us-nj"))
        XCTAssertEqual(nj.sources, ["https://pub.njleg.gov/bills/2022/PL23/266_.HTM", "https://pub.njleg.gov/Bills/2024/PL25/367_.HTM"])
        XCTAssertEqual(nj.deadline.days, 45)
        XCTAssertEqual(nj.deadline.extensionDays, 45)
    }
}

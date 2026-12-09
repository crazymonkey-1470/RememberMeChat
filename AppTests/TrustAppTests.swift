import XCTest
import RMCCore
@testable import RememberMeChat

/// The trust fixes (fix/trust) that live in the app rather than in RMCCore. Each test failed before its fix.
@MainActor
final class TrustAppTests: XCTestCase {
    private func reply(_ ai: String, _ facts: [String], complete: Bool = true) -> String {
        let list = facts.map { #"{"text":"\#($0)","basis":"stated","category":"other"}"# }.joined(separator: ",")
        return "{\"ai\":\"\(ai)\",\"complete\":\(complete),\"facts\":[\(list)]}"
    }

    private func memoryModel() -> AppModel {
        AppModel(launch: LaunchOptions(), realStore: InMemoryVaultStore(), sampleStore: InMemoryVaultStore())
    }

    // MARK: 2d The forget tracker

    /// A fact unticked in part 1 of a reply is still in the reply when part 2 completes it.
    func testUntickedInAnEarlierPartStillCountsAsReported() throws {
        let model = memoryModel()
        var v = Vault(now: Date())
        try v.importReply(reply("Gemini", ["Has a cat named Biscuit", "Likes green tea"]), pickedKey: "gemini", now: Date())
        let cat = try XCTUnwrap(v.facts.values.first { $0.text == "Has a cat named Biscuit" })
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: Date())
        model.restore(v)

        var part1 = try Importer.prepare(reply("Gemini", ["Has a cat named Biscuit", "Runs marathons"], complete: false),
                                         pickedKey: "gemini", pickedLabel: "Gemini")
        part1.reply.facts.removeAll { $0.text == "Has a cat named Biscuit" }
        part1.untickedKeys = [cat.key]
        _ = model.applyImport(part1)
        _ = model.applyImport(try Importer.prepare(reply("Gemini", ["Likes green tea"]), pickedKey: "gemini", pickedLabel: "Gemini"))

        XCTAssertEqual(model.vault.forgetStatus(factKey: cat.key, aiKey: "gemini"), .stillReported)
        XCTAssertFalse(String(decoding: try Backup.encodeVault(model.vault), as: UTF8.self).contains("untickedKeys"))
    }

    // MARK: 2e Delete everything

    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-wipe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func fileModel(_ dir: URL) -> AppModel {
        AppModel(launch: LaunchOptions(), realStore: FileVaultStore(fileName: "vault.json", directory: dir),
                 sampleStore: FileVaultStore(fileName: "sample.json", directory: dir))
    }

    private func files(_ dir: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
    }

    /// Before the fix the unreadable copy set aside at launch stayed behind.
    func testDeleteEverythingRemovesEveryFileTheAppWrote() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("not a vault".utf8).write(to: dir.appendingPathComponent("vault.json"))
        let model = fileModel(dir)
        XCTAssertNotNil(model.loadProblem)
        model.restore(SamplePerson.vault(now: Date()))
        model.loadSample()
        try model.shareStore?.save(reply("ChatGPT", ["Likes green tea"]))
        XCTAssertEqual(try files(dir).count, 3, "vault.json, sample.json and the unreadable copy")

        model.deleteEverything()
        XCTAssertEqual(try files(dir), [])
        XCTAssertEqual(model.shareStore?.hasPending, false)
        XCTAssertNil(model.deleteProblem)
        XCTAssertNil(model.loadProblem)
        XCTAssertTrue(model.vault.facts.isEmpty)
    }

    func testDeleteEverythingSaysWhatItCouldntDelete() throws {
        let dir = try tempDir()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let model = fileModel(dir)
        model.restore(SamplePerson.vault(now: Date()))
        XCTAssertEqual(try files(dir), ["vault.json"])
        // A folder that can't be changed: the file can't be removed.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)

        XCTAssertFalse(model.deleteEverything())
        XCTAssertEqual(model.deleteProblem,
                       "These files are still on this iPhone: vault.json. Try again. If they stay, deleting the app removes them.")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        XCTAssertTrue(model.deleteEverything())
        XCTAssertNil(model.deleteProblem)
        XCTAssertEqual(try files(dir), [])
    }

    // MARK: 2f Requests

    /// Before the fix every new request asked to delete too.
    func testANewRequestOnlyAsksToDeleteWhenStartedFromADeleteAction() {
        XCTAssertEqual(RequestSeed(aiKey: "chatgpt").kinds, [.access])
        XCTAssertFalse(RequestSeed(aiKey: "chatgpt", startAtPreview: true).kinds.contains(.delete))
    }

    func testFinishAndSendSeedsTheSameDraft() {
        let draft = PrivacyRequest(id: "draft-1", aiKey: "claude", kinds: [.access, .noTraining], jurisdictionId: "us-nj",
                                   factKeys: ["likes green tea"], subject: "S", body: "My own words", channel: .manual,
                                   createdAt: Date())
        let seed = RequestSeed(draft: draft)
        XCTAssertEqual(seed.draftId, "draft-1")
        XCTAssertEqual(seed.kinds, [.access, .noTraining])
        XCTAssertTrue(seed.startAtPreview)
    }

    // MARK: 2g Paste size

    func testAPasteOverTheLimitSaysSo() {
        XCTAssertEqual(AddAIScreen.message(for: .tooLong, ai: "ChatGPT"), ReplyParser.tooLongMessage(ai: "ChatGPT"))
        let over = String(repeating: "x", count: ReplyParser.maxBytes + 1)
        XCTAssertNil(AddAIScreen.namedAI(in: over, registry: .shared))
        guard case .failure(.tooLong) = Importer.read(over, pickedKey: "chatgpt", pickedLabel: "ChatGPT") else {
            return XCTFail("a paste over the limit was read")
        }
    }

    // MARK: 2i Debug builds never use the real IDs

    #if DEBUG
    /// Before the fix Debug used app.whataiknows, so a build signed with a personal team claimed the real ID.
    /// Release keeps app.whataiknows, app.whataiknows.share and group.app.whataiknows (scripts/check-binary.sh).
    func testDebugBuildsUseTheirOwnIDs() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "app.whataiknows.dev")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: PendingShareStore.groupInfoKey) as? String, "group.app.whataiknows.dev")
        let appex = try XCTUnwrap(Bundle.main.builtInPlugInsURL).appendingPathComponent("RememberMeShare.appex")
        let share = try XCTUnwrap(Bundle(url: appex))
        XCTAssertEqual(share.bundleIdentifier, "app.whataiknows.dev.share")
        XCTAssertEqual(share.object(forInfoDictionaryKey: PendingShareStore.groupInfoKey) as? String, "group.app.whataiknows.dev")
    }
    #endif
}

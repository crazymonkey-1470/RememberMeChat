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
}

import XCTest
@testable import RMCCore

/// Build 5 (Dec 12 2026): what TestFlight builds 3 and 4 saved still opens, with nothing lost. The files in
/// `Fixtures/saved-files` were written by each build's own code (build 3: b0dc487, build 4: 6f028b5) from the fictional
/// sample person, with grades, an edit, a move, a forget request, a re-import, a privacy request and settings.
/// Build 4 also saved Light as the appearance; build 3 had no such setting.
final class SavedFileCompatibilityTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/saved-files"), name)
        return try Data(contentsOf: url)
    }

    /// The JSON with its keys sorted, so two files compare by content, not by key order or spacing.
    private func canonical(_ data: Data) throws -> String {
        try canonical(JSONSerialization.jsonObject(with: data))
    }

    private func canonical(_ object: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: sortingSets(object), options: [.sortedKeys]),
               as: UTF8.self)
    }

    /// A request's `kinds` is a set, which Swift writes in a different order each run: compare it sorted.
    private func sortingSets(_ object: Any) -> Any {
        if let dictionary = object as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, value) in dictionary {
                out[key] = key == "kinds" ? ((value as? [String])?.sorted() ?? value) : sortingSets(value)
            }
            return out
        }
        if let array = object as? [Any] { return array.map(sortingSets) }
        return object
    }

    /// The same content in each file: what the writer made.
    private func checkContent(_ v: Vault, _ name: String) {
        XCTAssertEqual(v.schema, 1, name)
        XCTAssertEqual(v.facts.count, 11, name)
        XCTAssertEqual(v.grades.count, 12, name)
        XCTAssertEqual(v.imports.map(\.aiKey).sorted(), ["chatgpt", "claude", "gemini"], name)
        XCTAssertEqual(v.forgetRequests.count, 2, name)
        XCTAssertEqual(v.changes?.count, 1, name)
        XCTAssertEqual(v.history?.count, 4, name)
        XCTAssertTrue(v.facts.values.contains { $0.edited && $0.text.hasSuffix(" (edited)") }, name)
        XCTAssertEqual(v.privacyRequests.count, 1, name)
        XCTAssertEqual(v.privacyRequests.first?.channel, .email("privacy@example.com"), name)
        XCTAssertEqual(v.privacyRequests.first?.kinds, [.access, .delete], name)
        XCTAssertEqual(v.privacyRequests.first?.events.map(\.kind), [.sent], name)
        XCTAssertEqual(v.settings.name, "Sam Sample", name)
        XCTAssertEqual(v.settings.emails, ["chatgpt": "sam@example.com"], name)
        XCTAssertEqual(v.settings.jurisdictionId, "us-ca", name)
        XCTAssertEqual(v.settings.motion, false, name)
        XCTAssertEqual(v.settings.rememberIdentity, true, name)
        XCTAssertEqual(v.settings.checkupReminder, true, name)
        XCTAssertEqual(v.settings.dismissed.keys.sorted(), ["sampleTip"], name)
    }

    func testBuild3SavedMapOpensFollowsTheIPhoneAndSavesBackUnchanged() throws {
        let saved = try data("vault-build3")
        let vault = try Backup.decodeVault(saved)
        checkContent(vault, "build 3")
        XCTAssertNil(vault.settings.appearance, "no choice saved, so the app follows the iPhone's Light or Dark setting")
        XCTAssertFalse(Backup.hasStoredPastes(saved))
        // Saved again by this build: every key and value the same, and no new key.
        XCTAssertEqual(try canonical(Backup.encodeVault(vault)), try canonical(saved))
    }

    func testBuild4SavedMapKeepsItsLightOrDarkChoiceAndSavesBackUnchanged() throws {
        let saved = try data("vault-build4")
        let vault = try Backup.decodeVault(saved)
        checkContent(vault, "build 4")
        XCTAssertEqual(vault.settings.appearance, "light")
        XCTAssertEqual(try canonical(Backup.encodeVault(vault)), try canonical(saved))
    }

    func testBackupsFromBuilds3And4Restore() throws {
        for (name, appearance) in [("backup-build3", nil), ("backup-build4", "light")] as [(String, String?)] {
            let file = try data(name)
            let vault = try Backup.decode(file)
            checkContent(vault, name)
            XCTAssertEqual(vault.settings.appearance, appearance, name)
            let top = try XCTUnwrap(JSONSerialization.jsonObject(with: file) as? [String: Any], name)
            XCTAssertEqual(try canonical(Backup.encodeVault(vault)), try canonical(XCTUnwrap(top["vault"], name)), name)
        }
    }
}

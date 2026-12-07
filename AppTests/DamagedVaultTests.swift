import XCTest
import RMCCore
@testable import RememberMeChat

/// Overnight audit, Phase 4: a damaged or half-written vault file starts the app fresh,
/// says so, and keeps the old file (moved aside, never overwritten).
final class DamagedVaultTests: XCTestCase {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("rmc-damaged-\(UUID().uuidString)", isDirectory: true)
    }

    @MainActor
    private func launch(_ dir: URL) -> AppModel {
        AppModel(launch: LaunchOptions(),
                 realStore: FileVaultStore(fileName: "vault.json", directory: dir),
                 sampleStore: FileVaultStore(fileName: "sample.json", directory: dir))
    }

    private func keptFiles(_ dir: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("unreadable-") }
    }

    @MainActor
    private func checkRecovery(from damaged: Data, file: StaticString = #filePath, line: UInt = #line) throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try damaged.write(to: dir.appendingPathComponent("vault.json"))

        let model = launch(dir)
        XCTAssertEqual(model.loadProblem, "Your saved map couldn't be read, so What AI Knows started fresh. The old file was kept.", file: file, line: line)
        XCTAssertTrue(model.vault.visibleFacts.isEmpty, file: file, line: line)
        let kept = try keptFiles(dir)
        XCTAssertEqual(kept.count, 1, file: file, line: line)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(kept.first)), damaged, "the old bytes are kept as they were", file: file, line: line)

        // Saving the fresh map never touches the kept file, and the next launch is quiet.
        model.restore(SamplePerson.vault(now: Date(timeIntervalSince1970: 1_796_472_000)))
        model.saveNow()
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(kept.first)), damaged, file: file, line: line)
        let again = launch(dir)
        XCTAssertNil(again.loadProblem, file: file, line: line)
        XCTAssertEqual(again.vault, model.vault, file: file, line: line)
    }

    @MainActor
    func testGarbageFileStartsFreshAndKeepsTheOldFile() throws {
        try checkRecovery(from: Data([0xFF, 0x00, 0x7B, 0x22, 0xC3, 0x28]) + Data(repeating: 0x41, count: 500))
    }

    @MainActor
    func testHalfWrittenFileStartsFreshAndKeepsTheOldFile() throws {
        let whole = try Backup.encodeVault(SamplePerson.vault(now: Date(timeIntervalSince1970: 1_796_472_000)))
        try checkRecovery(from: whole.prefix(whole.count / 2))
    }

    @MainActor
    func testEmptyFileStartsFreshAndKeepsTheOldFile() throws {
        try checkRecovery(from: Data())
    }
}

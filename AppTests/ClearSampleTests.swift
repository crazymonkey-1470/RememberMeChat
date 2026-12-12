import XCTest
import RMCCore
@testable import RememberMeChat

/// "Clear sample" reads your saved map before it deletes or switches anything, so a map that can't be opened is
/// never swapped for an empty one (build 4). Fictional data only.
@MainActor
final class ClearSampleTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-clear-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var realURL: URL { dir.appendingPathComponent("vault.json") }
    private var sampleURL: URL { dir.appendingPathComponent("sample.json") }

    private func launch(sampleStore: (any VaultStore)? = nil) -> AppModel {
        AppModel(launch: LaunchOptions(),
                 realStore: FileVaultStore(fileName: "vault.json", directory: dir),
                 sampleStore: sampleStore ?? FileVaultStore(fileName: "sample.json", directory: dir))
    }

    /// A map of your own: the fictional sample person from a fixed date, with one fact graded.
    private func mine() -> Vault {
        var vault = SamplePerson.vault(now: Date(timeIntervalSince1970: 1_796_472_000))
        vault.grade(factId: vault.visibleFacts[0].id, .no, now: Date(timeIntervalSince1970: 1_796_472_100))
        return vault
    }

    private func writeSample() throws {
        try FileVaultStore(fileName: "sample.json", directory: dir).save(SamplePerson.vault(now: Date()), includeInBackups: false)
    }

    private func setAside() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("unreadable-") }
    }

    func testSwitchingMapsClearsProgressAndRejectsPendingSwipes() throws {
        let model = launch()
        model.restore(mine())
        let original = model.vault
        let card = try XCTUnwrap(original.guessDeck().first)
        let previous = model.gradingSession
        model.grade(card.id, .yes, deckSession: previous)
        XCTAssertEqual(model.gradedThisSession, 1)
        model.loadSample()
        XCTAssertEqual(model.gradedThisSession, 0)
        XCTAssertNil(model.undoLastGrade())
        let sample = try XCTUnwrap(model.vault.guessDeck().first)
        model.grade(sample.id, .no, deckSession: model.gradingSession)
        XCTAssertTrue(model.clearSample())
        XCTAssertEqual(model.gradedThisSession, 0)
        XCTAssertNil(model.undoLastGrade())
        model.restore(original)
        model.grade(card.id, .no, deckSession: previous)
        XCTAssertEqual(model.vault.grades, original.grades)
        XCTAssertNil(model.undoLastGrade())
    }

    func testUndoOnlyCountsDeckActionsAndCannotCrossMaps() throws {
        let model = launch()
        model.loadSample()
        let card = try XCTUnwrap(model.vault.guessDeck().first)
        model.grade(card.id, .yes, deckSession: model.gradingSession)
        model.grade(card.id, .no)
        XCTAssertEqual(model.undoLastGrade(), card.id)
        XCTAssertEqual(model.gradedThisSession, 1)
        XCTAssertEqual(model.undoLastGrade(), card.id)
        XCTAssertEqual(model.gradedThisSession, 0)
        model.deleteFact(card.id)
        let undo = try XCTUnwrap(model.toast)
        XCTAssertTrue(model.clearSample())
        XCTAssertNil(model.toast)
        model.performToastAction(undo)
        XCTAssertTrue(model.vault.facts.isEmpty)
    }

    func testRestoreAndEraseInvalidatePendingUndo() throws {
        let model = launch()
        for erase in [false, true] {
            model.restore(mine())
            let card = try XCTUnwrap(model.vault.guessDeck().first)
            model.grade(card.id, .yes, deckSession: model.gradingSession)
            model.deleteFact(card.id)
            let undo = try XCTUnwrap(model.toast)
            if erase { XCTAssertTrue(model.deleteEverything()) }
            else { model.restore(Vault(now: Date())) }
            XCTAssertEqual(model.gradedThisSession, 0)
            XCTAssertNil(model.undoLastGrade())
            XCTAssertNil(model.toast)
            model.performToastAction(undo)
            XCTAssertTrue(model.vault.facts.isEmpty)
        }
    }

    func testClearingTheSampleBringsBackYourSavedMap() throws {
        let model = launch()
        model.restore(mine())
        let saved = model.vault
        model.loadSample()
        XCTAssertTrue(model.isSample)
        // A light or dark choice made in the sample stays.
        model.vault.settings.appearance = "light"
        model.saveNow()

        XCTAssertTrue(model.clearSample())
        XCTAssertFalse(model.isSample)
        XCTAssertNil(model.sampleProblem)
        XCTAssertEqual(model.vault.facts, saved.facts)
        XCTAssertEqual(model.vault.settings.appearance, "light")
        XCTAssertFalse(FileManager.default.fileExists(atPath: sampleURL.path))

        let again = launch()
        XCTAssertFalse(again.isSample)
        XCTAssertEqual(again.vault.facts, saved.facts)
        XCTAssertEqual(again.vault.settings.appearance, "light")
    }

    func testClearingTheSampleWithNoSavedMapStartsEmpty() throws {
        try writeSample()
        let model = launch()
        XCTAssertTrue(model.isSample)
        XCTAssertFalse(FileManager.default.fileExists(atPath: realURL.path))

        XCTAssertTrue(model.clearSample())
        XCTAssertFalse(model.isSample)
        XCTAssertTrue(model.vault.visibleFacts.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sampleURL.path))
    }

    func testAnUnreadableSavedMapKeepsTheSampleAndDeletesNothing() async throws {
        let damaged = Data([0xFF, 0x00, 0x7B, 0x22]) + Data(repeating: 0x41, count: 300)
        try damaged.write(to: realURL)
        try writeSample()
        let model = launch()
        XCTAssertTrue(model.isSample)

        XCTAssertFalse(model.clearSample())
        XCTAssertTrue(model.isSample)
        XCTAssertEqual(model.sampleProblem, "Your saved map couldn't be opened, so the sample stays for now. Nothing was deleted.")
        XCTAssertEqual(try Data(contentsOf: realURL), damaged)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sampleURL.path))
        XCTAssertEqual(try setAside(), [], "nothing is moved aside either")

        // Saves after that, now and in the background, go to the sample and never touch the saved map.
        let fact = model.vault.visibleFacts[0].id
        model.grade(fact, .yes)
        model.saveNow()
        model.mutate { $0.settings.appearance = "dark" }
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(try Data(contentsOf: realURL), damaged)
        let sample = try XCTUnwrap(FileVaultStore(fileName: "sample.json", directory: dir).load())
        XCTAssertEqual(sample.settings.appearance, "dark")

        // The next launch opens the sample again; the saved map is still as it was.
        let again = launch()
        XCTAssertTrue(again.isSample)
        XCTAssertNil(again.loadProblem)
        XCTAssertEqual(try Data(contentsOf: realURL), damaged)
    }

    func testASampleThatCantBeDeletedStays() throws {
        let stuck = StuckStore()
        let stuckModel = launch(sampleStore: stuck)
        stuckModel.restore(mine())
        stuckModel.loadSample()
        XCTAssertTrue(stuckModel.isSample)
        let saved = try Data(contentsOf: realURL)

        let card = try XCTUnwrap(stuckModel.vault.guessDeck().first)
        stuckModel.grade(card.id, .yes, deckSession: stuckModel.gradingSession)
        XCTAssertFalse(stuckModel.clearSample())
        XCTAssertEqual(stuckModel.gradedThisSession, 1)
        XCTAssertEqual(stuckModel.undoLastGrade(), card.id)
        XCTAssertTrue(stuckModel.isSample)
        XCTAssertEqual(stuckModel.sampleProblem, "The sample couldn't be cleared, so it stays for now. Your saved map wasn't changed. Try again.")
        XCTAssertNotNil(stuck.stored)
        XCTAssertEqual(try Data(contentsOf: realURL), saved)
    }
}

/// Keeps the sample in memory and refuses to delete it.
@MainActor
private final class StuckStore: VaultStore {
    struct Refused: Error {}
    private(set) var stored: Vault?
    var exists: Bool { stored != nil }
    func load() throws -> Vault? { stored }
    func save(_ vault: Vault, includeInBackups: Bool) throws { stored = vault }
    func delete() throws { throw Refused() }
    func wipe() -> [String] { [] }
}

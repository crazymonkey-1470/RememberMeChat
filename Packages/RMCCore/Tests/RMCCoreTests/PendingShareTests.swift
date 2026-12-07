import XCTest
@testable import RMCCore

/// Phase 2, S1: the store the share extension writes and the app reads.
final class PendingShareTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("pending-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTakeReturnsTheShareOnce() throws {
        let store = PendingShareStore(directory: directory)
        XCTAssertNil(store.take())
        try store.save("```json\n{\"rmc\": \"0.1\"}\n```")
        XCTAssertTrue(store.hasPending)
        XCTAssertEqual(store.take(), "```json\n{\"rmc\": \"0.1\"}\n```")
        XCTAssertFalse(store.hasPending)
        XCTAssertNil(store.take())
    }

    func testANewerShareReplacesTheOlder() throws {
        let store = PendingShareStore(directory: directory)
        try store.save("first")
        try store.save("second")
        XCTAssertEqual(store.take(), "second")
    }

    func testEmptyAndHugeSharesAreRefused() throws {
        let store = PendingShareStore(directory: directory)
        XCTAssertThrowsError(try store.save("  \n ")) { XCTAssertEqual($0 as? PendingShareStore.SaveError, .empty) }
        let huge = String(repeating: "a", count: PendingShareStore.maxBytes + 1)
        XCTAssertThrowsError(try store.save(huge)) { XCTAssertEqual($0 as? PendingShareStore.SaveError, .tooLong) }
        XCTAssertFalse(store.hasPending)
    }

    func testClearDeletesIt() throws {
        let store = PendingShareStore(directory: directory)
        try store.save("reply")
        store.clear()
        XCTAssertNil(store.take())
    }

    func testASharedReplyReadsLikeAPastedOne() throws {
        let store = PendingShareStore(directory: directory)
        let reply = """
        ```json
        {"rmc": "0.1", "ai": "Claude", "memory_access": ["saved_memory"], "complete": true,
         "facts": [{"text": "Likes hiking", "category": "interests", "scope": "personal", "basis": "stated", "source": "saved_memory"}]}
        ```
        """
        try store.save(reply)
        let outcome = Importer.read(try XCTUnwrap(store.take()), pickedKey: "chatgpt", pickedLabel: "ChatGPT")
        guard case .ok(let prepared) = outcome else { return XCTFail("expected ok, got \(outcome)") }
        XCTAssertEqual(prepared.aiKey, "claude")
        XCTAssertEqual(prepared.reply.facts.map(\.text), ["Likes hiking"])
    }

    func testOnlyALink() {
        XCTAssertTrue(PendingShareStore.isOnlyALink("https://chatgpt.com/share/abc123"))
        XCTAssertTrue(PendingShareStore.isOnlyALink("  https://claude.ai/share/x\n"))
        XCTAssertFalse(PendingShareStore.isOnlyALink("Here is a link https://chatgpt.com/share/abc"))
        XCTAssertFalse(PendingShareStore.isOnlyALink("{\"rmc\":\"0.1\"}"))
        XCTAssertFalse(PendingShareStore.isOnlyALink(""))
    }
}

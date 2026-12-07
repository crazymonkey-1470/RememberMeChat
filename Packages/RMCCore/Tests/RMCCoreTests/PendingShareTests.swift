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

    /// Overnight audit, Phase 4: Safari (iOS 26 simulator) shares a page as one `public.url` attachment with the
    /// page title as the content text, so the extension saved "Example Domain" as a reply. A link with a
    /// one-line title is still only a link.
    func testSafariPageWithATitleIsOnlyALink() {
        typealias A = PendingShareStore.Attachment
        let link = A(isText: false, isLink: true)
        XCTAssertEqual(PendingShareStore.source(of: [link], contentText: "Example Domain"), .linkOnly)
        XCTAssertEqual(PendingShareStore.source(of: [link], contentText: nil), .linkOnly)
        let page = A(isText: true, isLink: true)
        XCTAssertEqual(PendingShareStore.source(of: [page], contentText: nil), .linkOnly)
        // Real text still wins over a link next to it, whatever the order.
        XCTAssertEqual(PendingShareStore.source(of: [page, A(isText: true, isLink: false)], contentText: nil), .attachment(1))
        XCTAssertEqual(PendingShareStore.source(of: [link], contentText: "Likes hiking\nLives in Ohio"), .contentText("Likes hiking\nLives in Ohio"))
        XCTAssertEqual(PendingShareStore.source(of: [], contentText: "The reply"), .contentText("The reply"))
        XCTAssertEqual(PendingShareStore.source(of: [A(isText: true, isLink: false)], contentText: nil), .attachment(0))
        XCTAssertEqual(PendingShareStore.source(of: [], contentText: nil), .nothing)
        XCTAssertEqual(PendingShareStore.source(of: [], contentText: ""), .nothing)
    }

    /// Overnight audit, Phase 4: Safari shares selected text as `public.plain-text` that can't be loaded as an
    /// NSString ("Could not coerce an item to class NSString"), so the extension said "Nothing to save". The
    /// extension now loads the raw item and reads whichever form it comes in.
    func testSharedTextIsReadInEveryForm() throws {
        let reply = "Likes hiking\nLives in Ohio — café"
        XCTAssertEqual(PendingShareStore.text(fromItem: reply), reply)
        XCTAssertEqual(PendingShareStore.text(fromItem: NSString(string: reply)), reply)
        XCTAssertEqual(PendingShareStore.text(fromItem: Data(reply.utf8)), reply)
        XCTAssertEqual(PendingShareStore.text(fromItem: reply.data(using: .utf16)), reply)
        XCTAssertEqual(PendingShareStore.text(fromItem: NSAttributedString(string: reply)), reply)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-share-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(reply.utf8).write(to: file)
        XCTAssertEqual(PendingShareStore.text(fromItem: file), reply)
        XCTAssertNil(PendingShareStore.text(fromItem: nil))
        XCTAssertNil(PendingShareStore.text(fromItem: 42))
        XCTAssertNil(PendingShareStore.text(fromItem: URL(string: "https://example.com/")!), "a web link is never fetched")
    }
}

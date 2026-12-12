import XCTest
import RMCCore
@testable import RememberMeChat

/// What the help under "Open" says matches where the button really goes (Codex review, Dec 11; Muse in Instagram,
/// Dec 12).
@MainActor
final class OpenLinkHelpTests: XCTestCase {
    private func help(_ key: String) -> String {
        let info = ServiceRegistry.shared.info(for: key)
        return AddAIScreen.openHelp(key: key, label: info.label, website: info.website)
    }

    func testAddSaysWhatOpenDoesForEachAI() {
        for key in ["chatgpt", "claude", "grok"] {
            XCTAssertTrue(help(key).contains("starts a new chat with it"), key)
        }
        XCTAssertEqual(help("gemini"), "Open Gemini copies the prompt and tries the Gemini app first, then its website. Gemini opens without the prompt, so tap the message box, tap Paste, and send. Use a personal account, not a work one.")
        XCTAssertEqual(help("copilot"), "Open Copilot copies the prompt and opens its website. Start a new chat, paste the prompt, and send. Use a personal account, not a work one.")
        XCTAssertEqual(help("muse"), "Open Instagram copies the prompt and opens your Instagram messages. Start a chat with Muse in your messages, paste the prompt, and send. Use a personal account, not a work one.")
        XCTAssertEqual(AddAIScreen.openHelp(key: "other", label: "Perplexity", website: ""),
                       "Open a new chat in Perplexity, paste it, and send. Use a personal account, not a work one.")
    }

    func testTheSettingsCheckSaysWhereOpenGoes() {
        func check(_ key: String) -> String {
            let info = ServiceRegistry.shared.info(for: key)
            return SettingsCheckSheet.openHelp(AppLinks.open(key, website: info.website), label: info.label)
        }
        XCTAssertEqual(check("chatgpt"), "Tries the ChatGPT app first, then its website. Then follow the path above.")
        XCTAssertEqual(check("gemini"), "Tries the Gemini app first, then its website. Then follow the path above.")
        XCTAssertEqual(check("copilot"), "Opens Copilot's website. Then follow the path above.")
        XCTAssertEqual(check("muse"), "Opens Muse in the App Store. Tap Open there if it's on this iPhone. Then follow the path above.")
    }

    /// A second tap while the first open is still being handed over does nothing (Codex review, Dec 11), and the links
    /// are tried in order, the website only after no app opened.
    func testASecondTapWhileTheFirstIsGoingOpensNothingMore() async throws {
        let links = AppLinks.newChat("claude", website: "https://claude.ai")
        let asked = Asked()
        let slow: AppOpener.Opener = { url, appOnly in
            asked.add(url, appOnly)
            try? await Task.sleep(for: .milliseconds(300))
            return false
        }
        let first = Task { await AppOpener.open(links, using: slow) }
        try await Task.sleep(for: .milliseconds(50))
        let second = await AppOpener.open(links, using: slow)
        let firstResult = await first.value
        XCTAssertFalse(second)
        XCTAssertFalse(firstResult)
        XCTAssertEqual(asked.items, ["app-only https://claude.ai/new", "claude://", "https://claude.ai/new"])

        // Once the first has finished, the next tap works again; an app that opens stops there.
        let again = Asked()
        let opens: AppOpener.Opener = { url, appOnly in again.add(url, appOnly); return appOnly }
        let opened = await AppOpener.open(links, using: opens)
        XCTAssertTrue(opened)
        XCTAssertEqual(again.items, ["app-only https://claude.ai/new"])
    }
}

/// The links handed to the system, without their prompt.
@MainActor
private final class Asked {
    var items: [String] = []
    func add(_ url: URL, _ appOnly: Bool) {
        items.append("\(appOnly ? "app-only " : "")\(url.scheme ?? "")://\(url.host ?? "")\(url.path)")
    }
}

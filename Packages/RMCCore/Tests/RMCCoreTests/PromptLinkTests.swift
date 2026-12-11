import XCTest
@testable import RMCCore

/// The "Open ChatGPT" link that carries the master prompt.
final class PromptLinkTests: XCTestCase {
    private func query(_ url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
    }

    func testChatGPTAndClaudeCarryTheWholePrompt() throws {
        let chatgpt = try XCTUnwrap(PromptLink.url(for: "chatgpt", website: "https://chatgpt.com"))
        XCTAssertEqual(chatgpt.host, "chatgpt.com")
        XCTAssertEqual(query(chatgpt), Prompts.master)
        let claude = try XCTUnwrap(PromptLink.url(for: "claude", website: "https://claude.ai"))
        XCTAssertEqual(claude.host, "claude.ai")
        XCTAssertEqual(claude.path, "/new")
        XCTAssertEqual(query(claude), Prompts.master)
        XCTAssertTrue(PromptLink.fillsPrompt("chatgpt"))
        XCTAssertTrue(PromptLink.fillsPrompt("claude"))
    }

    func testEverySpecialCharacterIsEncoded() throws {
        let prompt = "a&b=c?d#e+f g/h\n“quoted” — émoji 🙂 100%"
        let url = try XCTUnwrap(PromptLink.url(for: "chatgpt", website: "", prompt: prompt))
        XCTAssertEqual(query(url), prompt)
        let raw = url.absoluteString.dropFirst("https://chatgpt.com/?q=".count)
        XCTAssertFalse(raw.contains { "&=?#+ /\n".contains($0) || !$0.isASCII }, String(raw))
    }

    func testGrokAndCopilotTryTheLinkToo() throws {
        let hosts = ["grok": "grok.com", "copilot": "copilot.microsoft.com"]
        for (key, host) in hosts {
            let url = try XCTUnwrap(PromptLink.url(for: key, website: "https://example.com"), key)
            XCTAssertEqual(url.host, host, key)
            XCTAssertEqual(query(url), Prompts.master, key)
            XCTAssertTrue(PromptLink.fillsPrompt(key), key)
        }
    }

    /// Google documents no link that fills Gemini's prompt, and `?q=` didn't on Andrew's iPhone (Dec 11): the prompt
    /// is pasted, and the help line says so.
    func testGeminiDoesNotPretendToFillThePrompt() {
        XCTAssertFalse(PromptLink.fillsPrompt("gemini"))
        XCTAssertEqual(PromptLink.url(for: "gemini", website: "https://gemini.google.com"), URL(string: "https://gemini.google.com"))
    }

    func testOtherAIsOpenTheirWebsite() {
        XCTAssertEqual(PromptLink.url(for: "someai", website: "https://some.ai"), URL(string: "https://some.ai"))
        XCTAssertFalse(PromptLink.fillsPrompt("someai"))
        XCTAssertNil(PromptLink.url(for: "other", website: ""))
    }

    func testTheLinkIsAReasonableLength() throws {
        for key in PromptLink.prefill.keys {
            let url = try XCTUnwrap(PromptLink.url(for: key, website: ""), key)
            XCTAssertLessThan(url.absoluteString.count, 8_000, "\(key): long links can be cut off by apps and browsers")
        }
    }

    // MARK: Opening the app (Andrew, Dec 11: "Open ChatGPT" went to the website though the app was installed)

    private func strings(_ links: AppLinks) -> [String] {
        links.app.map { link in
            switch link {
            case .universal(let url): return "app-only " + url.absoluteString
            case .scheme(let url): return "scheme " + url.absoluteString
            }
        }
    }

    func testEveryKnownAITriesItsAppBeforeTheWebsite() throws {
        let registry = ServiceRegistry.shared
        for key in ["chatgpt", "claude", "gemini", "grok", "copilot"] {
            let website = registry.info(for: key).website
            for links in [AppLinks.open(key, website: website), AppLinks.newChat(key, website: website)] {
                XCTAssertFalse(links.app.isEmpty, key)
                XCTAssertNotNil(links.web, key)
                // A universal link first (opens the app the system knows claims it), then a scheme.
                guard case .universal = links.app.first else { return XCTFail("\(key) starts with a scheme") }
                XCTAssertTrue(links.app.contains { if case .scheme = $0 { return true } else { return false } }, key)
            }
        }
    }

    func testChatGPTOpensItsAppByItsScheme() throws {
        let links = AppLinks.open("chatgpt", website: "https://chatgpt.com")
        XCTAssertEqual(strings(links), ["app-only https://chatgpt.com/", "scheme chatgpt://"])
        XCTAssertEqual(links.web, URL(string: "https://chatgpt.com/"))
        let chat = AppLinks.newChat("chatgpt", website: "https://chatgpt.com")
        guard case .universal(let url) = chat.app.first else { return XCTFail() }
        XCTAssertEqual(query(url), Prompts.master)
        XCTAssertEqual(query(try XCTUnwrap(chat.web)), Prompts.master)
    }

    /// claude.ai's app claims `/new` (with any query), not the bare address, so the settings check opens `/new`.
    func testClaudeOpensANewChatInItsApp() throws {
        let links = AppLinks.open("claude", website: "https://claude.ai")
        XCTAssertEqual(strings(links), ["app-only https://claude.ai/new", "scheme claude://claude.ai/new", "scheme claude://"])
        let chat = AppLinks.newChat("claude", website: "https://claude.ai")
        guard case .universal(let url) = chat.app.first else { return XCTFail() }
        XCTAssertEqual(url.path, "/new")
        XCTAssertEqual(query(url), Prompts.master)
    }

    func testGeminiOpensItsAppWithoutAPrompt() {
        let chat = AppLinks.newChat("gemini", website: "https://gemini.google.com")
        XCTAssertEqual(strings(chat), ["app-only https://gemini.google.com/app", "scheme googlegemini://"])
        XCTAssertEqual(chat.web, URL(string: "https://gemini.google.com/app"))
    }

    func testOtherAIsAndMuseOpenTheirWebsite() {
        XCTAssertEqual(AppLinks.open("other:perplexity", website: "https://perplexity.ai"),
                       AppLinks(app: [], web: URL(string: "https://perplexity.ai")))
        let muse = ServiceRegistry.shared.info(for: "muse").website
        XCTAssertEqual(AppLinks.newChat("muse", website: muse), AppLinks(app: [], web: URL(string: muse)))
        XCTAssertEqual(AppLinks.open("other", website: ""), AppLinks(app: [], web: nil))
    }
}

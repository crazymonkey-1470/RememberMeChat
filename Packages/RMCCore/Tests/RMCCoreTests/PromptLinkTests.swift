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

    func testGrokCarriesThePromptAndCopilotUsesItsWebsite() throws {
        let grok = try XCTUnwrap(PromptLink.url(for: "grok", website: "https://grok.com"))
        XCTAssertEqual(grok.host, "grok.com")
        XCTAssertEqual(query(grok), Prompts.master)
        XCTAssertTrue(PromptLink.fillsPrompt("grok"))
        XCTAssertFalse(PromptLink.fillsPrompt("copilot"))
        let copilot = AppLinks.newChat("copilot", website: "https://copilot.microsoft.com")
        XCTAssertEqual(copilot, AppLinks(app: [], web: URL(string: "https://copilot.microsoft.com/")))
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

    /// Codex review, Dec 11: only the routes the vendors' association files claim, in this order, then the website.
    func testChatGPTUsesClaimedAppLinksAndKeepsTheWebsiteFallback() throws {
        let links = AppLinks.open("chatgpt", website: "https://chatgpt.com")
        XCTAssertEqual(strings(links), ["app-only https://chatgpt.com/#native"])
        XCTAssertEqual(links.web, URL(string: "https://chatgpt.com/"))
        let chat = AppLinks.newChat("chatgpt", website: "https://chatgpt.com")
        guard case .universal(let url) = chat.app.first else { return XCTFail("The prompt link should be app-only") }
        XCTAssertEqual(url.host, "chatgpt.com")
        XCTAssertEqual(url.path, "/")
        XCTAssertEqual(query(url), Prompts.master)
        XCTAssertEqual(strings(chat).dropFirst(), ["app-only https://chatgpt.com/#native"])
        XCTAssertEqual(query(try XCTUnwrap(chat.web)), Prompts.master)
    }

    /// claude.ai's association file claims `/new`; Anthropic documents the bare `claude://` scheme.
    func testClaudeTriesTheUniversalLinkThenTheDocumentedScheme() throws {
        let links = AppLinks.open("claude", website: "https://claude.ai")
        XCTAssertEqual(strings(links), ["app-only https://claude.ai/new", "scheme claude://"])
        let chat = AppLinks.newChat("claude", website: "https://claude.ai")
        guard case .universal(let url) = chat.app.first else { return XCTFail("The prompt link should be app-only") }
        XCTAssertEqual(url.path, "/new")
        XCTAssertEqual(query(url), Prompts.master)
        XCTAssertEqual(strings(chat).dropFirst(), ["scheme claude://"])
    }

    func testGeminiTriesOnlyTheClaimedChatPathWithoutAPrompt() {
        for links in [AppLinks.open("gemini", website: ""), AppLinks.newChat("gemini", website: "")] {
            XCTAssertEqual(strings(links), ["app-only https://gemini.google.com/chat"])
            XCTAssertEqual(links.web, URL(string: "https://gemini.google.com/app"))
        }
    }

    func testGrokUsesTheClaimedRootWithoutAnUnverifiedScheme() {
        let links = AppLinks.open("grok", website: "")
        XCTAssertEqual(strings(links), ["app-only https://grok.com/"])
        XCTAssertEqual(links.web, URL(string: "https://grok.com/"))
        let chat = AppLinks.newChat("grok", website: "")
        XCTAssertEqual(chat.app.count, 1)
        XCTAssertTrue(strings(chat).first?.hasPrefix("app-only https://grok.com/?q=") == true)
    }

    func testNoAIUsesAnUnverifiedScheme() {
        let registry = ServiceRegistry.shared
        for service in registry.services {
            for links in [AppLinks.open(service.key, website: service.website), AppLinks.newChat(service.key, website: service.website)] {
                for case .scheme(let url) in links.app { XCTAssertEqual(url.absoluteString, "claude://", service.key) }
            }
        }
    }

    /// Andrew, Dec 12: Muse is mostly used in Instagram's messages. "Open Instagram" opens the inbox, in the app if
    /// it's installed (Instagram claims the path), else on the web. Its settings stay with the Muse app.
    func testMuseChatsInInstagramAndItsSettingsStayWithTheMuseApp() {
        let chat = AppLinks.newChat("muse", website: ServiceRegistry.shared.info(for: "muse").website)
        XCTAssertEqual(strings(chat), ["app-only https://www.instagram.com/direct/inbox/"])
        XCTAssertEqual(chat.web, URL(string: "https://www.instagram.com/direct/inbox/"))
        XCTAssertEqual(AppLinks.chatAppName("muse"), "Instagram")
        XCTAssertFalse(PromptLink.fillsPrompt("muse"))
        let settings = AppLinks.open("muse", website: ServiceRegistry.shared.info(for: "muse").website)
        XCTAssertEqual(settings.app, [])
        XCTAssertTrue(settings.webIsAppStore)
        for key in ["chatgpt", "claude", "gemini", "grok", "copilot"] { XCTAssertNil(AppLinks.chatAppName(key), key) }
    }

    func testOtherAIsOpenTheirAppLinksWebsite() {
        XCTAssertEqual(AppLinks.open("other:perplexity", website: "https://perplexity.ai"),
                       AppLinks(app: [], web: URL(string: "https://perplexity.ai")))
        XCTAssertEqual(AppLinks.newChat("other:perplexity", website: "https://perplexity.ai"),
                       AppLinks(app: [], web: URL(string: "https://perplexity.ai")))
        XCTAssertEqual(AppLinks.open("other", website: ""), AppLinks(app: [], web: nil))
        XCTAssertFalse(AppLinks(app: [], web: URL(string: "https://perplexity.ai")).webIsAppStore)
    }
}

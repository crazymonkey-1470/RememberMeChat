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

    func testGrokCopilotAndGeminiTryTheLinkToo() throws {
        let hosts = ["grok": "grok.com", "copilot": "copilot.microsoft.com", "gemini": "gemini.google.com"]
        for (key, host) in hosts {
            let url = try XCTUnwrap(PromptLink.url(for: key, website: "https://example.com"), key)
            XCTAssertEqual(url.host, host, key)
            XCTAssertEqual(query(url), Prompts.master, key)
            XCTAssertTrue(PromptLink.fillsPrompt(key), key)
        }
        XCTAssertEqual(try XCTUnwrap(PromptLink.url(for: "gemini", website: "")).path, "/app")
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
}

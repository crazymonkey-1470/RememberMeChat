import XCTest
@testable import RMCCore

/// Claude and Gemini get told where to look (Andrew, Dec 11: both said much less than ChatGPT). The wording here was
/// shown to Andrew before it shipped; a change to it should be too.
final class PromptPerAITests: XCTestCase {
    static let claudeAsk = "Before you answer, search our past chats one topic at a time: work, projects, money, health, family and friends, places, interests, plans and preferences. Then look through our most recent chats. Use what you find as well as your memory."
    static let geminiAsk = "Before you answer, if Personal Intelligence is on, go through each Google app I've connected, one at a time (like Search, YouTube, Gmail and Photos), and our past chats. Include what they show about me."

    func testClaudeIsAskedToSearchItsPastChats() {
        let prompt = Prompts.master(for: "claude")
        XCTAssertTrue(prompt.contains("this conversation.\n\n\(Self.claudeAsk)\n\nRules:"), prompt)
        XCTAssertEqual(prompt.replacingOccurrences(of: "\n\n\(Self.claudeAsk)", with: ""), Prompts.master)
    }

    func testGeminiIsAskedToGoThroughItsConnectedApps() {
        let prompt = Prompts.master(for: "gemini")
        XCTAssertTrue(prompt.contains("this conversation.\n\n\(Self.geminiAsk)\n\nRules:"), prompt)
        XCTAssertEqual(prompt.replacingOccurrences(of: "\n\n\(Self.geminiAsk)", with: ""), Prompts.master)
    }

    func testEveryOtherAIGetsThePlainPrompt() {
        for key in ["chatgpt", "grok", "copilot", "muse", "other", "other:perplexity"] {
            XCTAssertEqual(Prompts.master(for: key), Prompts.master, key)
        }
    }

    func testTheReplyFormatIsTheSameForEveryAI() {
        // The JSON block the parser reads is untouched.
        let json = String(Prompts.master[Prompts.master.firstIndex(of: "{")!...])
        for key in ["claude", "gemini"] { XCTAssertTrue(Prompts.master(for: key).hasSuffix(json), key) }
    }

    func testTheLinksCarryThePerAIPrompt() throws {
        let prompt = Prompts.master(for: "claude")
        let links = AppLinks.newChat("claude", website: "https://claude.ai", prompt: prompt)
        guard case .universal(let url) = links.app.first else { return XCTFail() }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
        XCTAssertEqual(q, prompt)
        XCTAssertLessThan(url.absoluteString.count, 8_000)
    }

    func testTipsSayWhatDecidesHowMuchTheyCanSee() {
        let registry = ServiceRegistry.shared
        XCTAssertEqual(registry.info(for: "claude").tip,
                       "Claude searches past chats only on a paid plan, with Settings › Your Claude › Search and reference chats turned on. Its memory works on every plan.")
        XCTAssertEqual(registry.info(for: "gemini").tip,
                       "Gemini can read your Search and YouTube history only if Personal Intelligence is on and those apps are connected: Settings › Personal Intelligence › Connected apps. Even then, Google says it doesn't use them for every answer.")
        XCTAssertNil(registry.info(for: "chatgpt").tip)
    }
}

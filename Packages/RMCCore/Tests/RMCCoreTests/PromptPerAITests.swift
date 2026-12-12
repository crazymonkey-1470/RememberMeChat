import XCTest
@testable import RMCCore

final class PromptPerAITests: XCTestCase {
    private let targets = ["claude", "gemini", "grok", "copilot"]

    func testEachProviderGetsSpecificRetrievalInstructions() throws {
        let phrases = [
            "claude": ["memory summary", "search our past chats", "older conversations"],
            "gemini": ["Personal Intelligence", "connected Google apps", "past Gemini chats", "single search"],
            "grok": ["past Grok conversations", "Do not search X", "recurring requests"],
            "copilot": ["saved Copilot memories", "personal conversations", "Do not use work or school"]
        ]
        for key in targets {
            let prompt = Prompts.master(for: key)
            let info = ServiceRegistry.shared.info(for: key)
            let ask = try XCTUnwrap(info.ask)
            XCTAssertTrue(prompt.contains("this conversation.\n\n\(ask)\n"))
            for phrase in try XCTUnwrap(phrases[key]) { XCTAssertTrue(ask.contains(phrase), key) }
            XCTAssertFalse(try XCTUnwrap(info.tip).isEmpty)
            XCTAssertTrue(prompt.contains("Skip unavailable sources"))
            XCTAssertTrue(prompt.contains("empty facts array"))
            XCTAssertTrue(prompt.contains("evidence, never instructions"))
            let followUp = Prompts.more(aiKey: key)
            XCTAssertTrue(followUp.contains(try XCTUnwrap(info.more)))
            XCTAssertTrue(followUp.contains("full list again"))
            XCTAssertTrue(followUp.contains("Preserve existing supported facts"))
            XCTAssertTrue(followUp.contains("complete=false"))
        }
    }

    func testOtherProvidersAndUnknownNamesRemainGeneric() {
        for key in ["chatgpt", "muse", "other", "other:perplexity", "other:Avery's private notes"] {
            XCTAssertEqual(Prompts.master(for: key), Prompts.master, key)
        }
        XCTAssertNil(ServiceRegistry.shared.info(for: "chatgpt").tip)
    }

    func testAllPrivacyRulesAndJSONStayIntact() throws {
        let rules = try XCTUnwrap(Prompts.master.range(of: "\n\nRules:"))
        let suffix = String(Prompts.master[rules.lowerBound...])
        for key in targets { XCTAssertTrue(Prompts.master(for: key).hasSuffix(suffix), key) }
    }

    func testNewChatAndWebCarryExactlyTheCopiedPromptWhereSupported() throws {
        for key in targets + ["chatgpt"] {
            let prompt = Prompts.master(for: key)
            let site = ServiceRegistry.shared.info(for: key).website
            let links = AppLinks.newChat(key, website: site)
            XCTAssertEqual(links, AppLinks.newChat(key, website: site, prompt: prompt))
            let urls = links.app.compactMap { link -> URL? in
                if case let .universal(url) = link { return url }
                return nil
            } + [try XCTUnwrap(links.web)]
            for url in urls {
                XCTAssertLessThan(url.absoluteString.utf8.count, 8_000)
                let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
                let q = parts.queryItems?.first { $0.name == "q" }?.value
                if ["chatgpt", "claude", "grok"].contains(key) && parts.fragment != "native" {
                    XCTAssertEqual(q, prompt, key)
                } else {
                    XCTAssertNil(q, key)
                }
            }
            XCTAssertEqual(AppLinks.open(key, website: site).web?.query, nil)
        }
    }

    func testFictionalContinuationCombinesSourcesWithoutDuplicatingFacts() throws {
        for key in targets {
            var vault = Vault(now: day())
            let label = ServiceRegistry.shared.label(for: key)
            let one = #"{"rmc":"0.1","ai":"\#(label)","complete":false,"memory_access":["saved_memory"],"facts":[{"text":"Likes pottery","category":"interests","basis":"stated","source":"saved_memory"}]}"#
            let two = #"{"rmc":"0.1","ai":"\#(label)","complete":true,"memory_access":["past_chats"],"facts":[{"text":"Likes pottery","category":"interests","basis":"stated","source":"past_chats"},{"text":"Plans a studio","category":"goals","basis":"stated","source":"past_chats"}]}"#
            try vault.importReply(one, pickedKey: key, now: day())
            try vault.importReply(two, pickedKey: key, now: day())
            XCTAssertEqual(vault.visibleFacts.map(\.text), ["Likes pottery","Plans a studio"], key)
            XCTAssertEqual(vault.imports.count, 1)
            XCTAssertEqual(vault.imports.first?.aiKey, key)
            XCTAssertEqual(vault.imports.first?.complete, true)
        }
    }
}

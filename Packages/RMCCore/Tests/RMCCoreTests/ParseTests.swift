import XCTest
@testable import RMCCore

final class ParseTests: XCTestCase {
    let one = #"{"rmc":"0.1","ai":"ChatGPT","memory_access":["saved_memory"],"complete":true,"facts":[{"text":"Likes tea","category":"preferences","scope":"personal","basis":"stated","source":"saved_memory"}]}"#

    func testFencedJSON() throws {
        let r = try ReplyParser.parse("```json\n\(one)\n```")
        XCTAssertEqual(r.facts.count, 1)
        XCTAssertEqual(r.ai, "ChatGPT")
        XCTAssertEqual(r.complete, true)
    }

    func testPlainFence() throws {
        let r = try ReplyParser.parse("```\n\(one)\n```")
        XCTAssertEqual(r.facts.first?.text, "Likes tea")
    }

    func testChatterAroundJSON() throws {
        let r = try ReplyParser.parse("Sure, here you go:\n\(one)\nHope that helps.")
        XCTAssertEqual(r.facts.count, 1)
    }

    func testSeveralBlocksJoinAndLastDecidesCompleteness() throws {
        let a = #"{"rmc":"0.1","ai":"Grok","complete":false,"facts":[{"text":"A one","category":"other"}]}"#
        let b = #"{"rmc":"0.1","ai":"Grok","complete":true,"facts":[{"text":"B two","category":"other"}]}"#
        let r = try ReplyParser.parse("```json\n\(a)\n```\ncontinue\n```json\n\(b)\n```")
        XCTAssertEqual(r.facts.map(\.text), ["A one", "B two"])
        XCTAssertEqual(r.complete, true)
        let r2 = try ReplyParser.parse("```json\n\(b)\n```\n```json\n\(a)\n```")
        XCTAssertEqual(r2.complete, false)
    }

    func testBlocksWithoutFactsAreIgnored() throws {
        let r = try ReplyParser.parse("```json\n{\"hello\": 1}\n```\n```json\n\(one)\n```")
        XCTAssertEqual(r.facts.count, 1)
    }

    func testTrailingCommasRepaired() throws {
        let r = try ReplyParser.parse(#"{"facts":[{"text":"Likes tea",},],}"#)
        XCTAssertEqual(r.facts.first?.text, "Likes tea")
    }

    func testCurlyQuotesRepaired() throws {
        let r = try ReplyParser.parse("{\u{201C}facts\u{201D}: [{\u{201C}text\u{201D}: \u{201C}Likes tea\u{201D}}]}")
        XCTAssertEqual(r.facts.first?.text, "Likes tea")
    }

    // Pastes as they come out of real chat apps.

    func testNonBreakingSpacesAndZeroWidthCharacters() throws {
        let nbsp = "\u{00A0}"
        let text = "\u{FEFF}{\n\(nbsp)\(nbsp)\"facts\":\u{200B} [\n\(nbsp)\(nbsp)\(nbsp)\(nbsp){\"text\":\(nbsp)\"Likes\(nbsp)tea\"}\n\(nbsp)\(nbsp)]\n}"
        let r = try ReplyParser.parse(text)
        XCTAssertEqual(r.facts.count, 1)
    }

    func testCommentsAreDroppedButURLsInStringsStay() throws {
        let text = """
        ```json
        {
          // what I remember
          "ai": "Gemini", /* product name */
          "facts": [
            {"text": "Reads https://example.com every day", "category": "interests"}, // from past chats
          ]
        }
        ```
        """
        let r = try ReplyParser.parse(text)
        XCTAssertEqual(r.ai, "Gemini")
        XCTAssertEqual(r.facts.first?.text, "Reads https://example.com every day")
    }

    func testRawNewlineInsideAString() throws {
        let r = try ReplyParser.parse("{\"facts\": [{\"text\": \"Likes tea\nand coffee\"}]}")
        XCTAssertEqual(r.facts.first?.text, "Likes tea and coffee")
    }

    func testCurlyQuotesInsideAFactSurviveATrailingCommaRepair() throws {
        let r = try ReplyParser.parse("{\"facts\": [{\"text\": \"Says \u{201C}cheers\u{201D} a lot\"},]}")
        XCTAssertEqual(r.facts.first?.text, "Says \u{201C}cheers\u{201D} a lot")
    }

    func testUppercaseFenceAndMissingClosingFence() throws {
        XCTAssertEqual(try ReplyParser.parse("```JSON\n\(one)\n```").facts.count, 1)
        XCTAssertEqual(try ReplyParser.parse("Here it is:\n```json\n\(one)\n").facts.count, 1)
    }

    func testTidyLeavesValidJSONAlone() {
        let text = #"{"a": "x, ]", "b": "// not a comment", "c": "\"quoted\" /* still text */"}"#
        XCTAssertEqual(ReplyParser.tidy(text), text)
    }

    func testSkippedSecretsArentSaved() throws {
        let paste = """
        ```json
        {"ai": "ChatGPT", "facts": [
          {"text": "My password is hunter2", "category": "other"},
          {"text": "Likes tea", "category": "preferences"}
        ]}
        ```
        """
        let p = try Importer.prepare(paste, pickedKey: "chatgpt", pickedLabel: "ChatGPT")
        XCTAssertEqual(p.reply.skippedSecrets, 1)

        // Minified on one line.
        let mini = #"{"ai":"ChatGPT","facts":[{"text":"Account 1234 5678 9012","category":"other"},{"text":"Likes tea"}]}"#
        let m = try Importer.prepare(mini, pickedKey: "chatgpt", pickedLabel: "ChatGPT")
        XCTAssertEqual(m.reply.skippedSecrets, 1)

        // The paste itself is never saved (fix/trust 2a), so a skipped secret can't be either.
        var vault = Vault(now: Date())
        _ = vault.apply(p, now: Date())
        _ = vault.apply(m, now: Date())
        let saved = String(decoding: try Backup.encodeVault(vault), as: UTF8.self)
        XCTAssertTrue(saved.contains("Likes tea"))
        XCTAssertFalse(saved.contains("hunter2"))
        XCTAssertFalse(saved.contains("9012"))
    }

    func testNoJSON() {
        // Phase 2: "I don't remember anything about you." is now a refusal (see DECISIONS.md), so plain
        // text with no JSON, list or refusal wording is the no-JSON case.
        XCTAssertThrowsError(try ReplyParser.parse("Sorry, I'm not sure what you mean.")) { XCTAssertEqual($0 as? ParseError, .noJSON) }
        XCTAssertEqual(ReplyParser.read("I don't remember anything about you."), .refusal(ai: nil))
    }

    func testEmptyPaste() {
        XCTAssertThrowsError(try ReplyParser.parse("")) { XCTAssertEqual($0 as? ParseError, .noJSON) }
        XCTAssertThrowsError(try ReplyParser.parse("   \n  ")) { XCTAssertEqual($0 as? ParseError, .noJSON) }
    }

    func testBrokenJSON() {
        XCTAssertThrowsError(try ReplyParser.parse(#"{"facts": [{"text": "Likes tea"#)) { _ in }
        XCTAssertThrowsError(try ReplyParser.parse("```json\n{\"facts\": [ {\"text\": \"x\" \n```")) { XCTAssertEqual($0 as? ParseError, .broken) }
    }

    func testZeroFacts() {
        XCTAssertThrowsError(try ReplyParser.parse(#"{"rmc":"0.1","facts":[]}"#)) { XCTAssertEqual($0 as? ParseError, .zeroFacts) }
    }

    func testBrokenReplyFixture() throws {
        let p = try Importer.prepare(Fixture.text("broken-reply.txt"), pickedKey: "copilot", pickedLabel: "Copilot")
        XCTAssertEqual(p.aiKey, "copilot")
        XCTAssertTrue(p.reply.complete)
        XCTAssertEqual(p.reply.memoryAccess, [.saved_memory])
        XCTAssertEqual(p.reply.facts.map(\.text), ["Prefers dark mode", "Enjoys hiking", "Manages a small team"])
        XCTAssertEqual(p.reply.facts[0].category, .preferences)
        XCTAssertEqual(p.reply.facts[0].basis, .stated)
        // Phase 2 6.2: "hobbies" and "history" are now known synonyms (was other and this_chat).
        XCTAssertEqual(p.reply.facts[1].category, .interests)
        XCTAssertEqual(p.reply.facts[1].basis, .inferred)
        XCTAssertEqual(p.reply.facts[1].source, .past_chats)
        XCTAssertEqual(p.reply.facts[2].category, .work)
        XCTAssertEqual(p.reply.facts[2].basis, .inferred)
        XCTAssertEqual(p.reply.skippedSecrets, 1)
        XCTAssertEqual(Cleanup.skippedNotice(p.reply.skippedSecrets), "Skipped 1 item that looked like a password, key or account number.")
        XCTAssertEqual(Cleanup.skippedNotice(2), "Skipped 2 items that looked like passwords, keys or account numbers.")
        XCTAssertNil(Cleanup.skippedNotice(0))
    }
}

final class CleanupTests: XCTestCase {
    func clean(_ facts: String, extra: String = "") throws -> CleanReply {
        try Cleanup.clean(ReplyParser.parse("{\(extra)\"facts\":[\(facts)]}"))
    }

    func testCoercions() throws {
        let r = try clean(#"{"text":"  Likes   green\n tea ","category":" Hobbies ","scope":"family","basis":"maybe","source":"history"}"#)
        let f = r.facts[0]
        XCTAssertEqual(f.text, "Likes green tea")
        XCTAssertEqual(f.category, .interests) // phase 2 6.2 synonym (v1: other)
        XCTAssertEqual(f.scope, .personal)
        XCTAssertEqual(f.basis, .inferred)
        XCTAssertEqual(f.source, .past_chats) // phase 2 6.2 synonym (v1: this_chat)
        let unknown = try clean(#"{"text":"Likes tea","category":"Snacks","source":"browsing history"}"#).facts[0]
        XCTAssertEqual(unknown.category, .other)
        XCTAssertEqual(unknown.source, .this_chat)
        let r2 = try clean(#"{"text":"Works nights","category":"WORK","scope":"Work","basis":"Stated","source":"Past_Chats"}"#)
        XCTAssertEqual(r2.facts[0].category, .work)
        XCTAssertEqual(r2.facts[0].scope, .work)
        XCTAssertEqual(r2.facts[0].basis, .stated)
        XCTAssertEqual(r2.facts[0].source, .past_chats)
        let r3 = try clean(#"{"text":"No fields"}"#)
        XCTAssertEqual(r3.facts[0].category, .other)
        XCTAssertEqual(r3.facts[0].basis, .inferred)
    }

    func testCompleteAndVersion() throws {
        XCTAssertTrue(try clean(#"{"text":"A b"}"#).complete)
        XCTAssertFalse(try clean(#"{"text":"A b"}"#, extra: #""complete":false,"#).complete)
        XCTAssertNoThrow(try clean(#"{"text":"A b"}"#, extra: #""rmc":"0.2","#))
        XCTAssertNoThrow(try clean(#"{"text":"A b"}"#, extra: #""rmc":0.1,"#))
        XCTAssertThrowsError(try clean(#"{"text":"A b"}"#, extra: #""rmc":"1.0","#))
    }

    func testUserPrefixes() {
        XCTAssertEqual(Cleanup.cleanText("The user likes tea"), "Likes tea")
        XCTAssertEqual(Cleanup.cleanText("THE USER likes tea"), "Likes tea")
        XCTAssertEqual(Cleanup.cleanText("User prefers cats"), "Prefers cats")
        XCTAssertEqual(Cleanup.cleanText("user's dog is Rex"), "User's dog is Rex")
        XCTAssertNil(Cleanup.cleanText("   "))
        XCTAssertNil(Cleanup.cleanText("The user "))
    }

    func testLengthCut() {
        let long = String(repeating: "a", count: 250)
        XCTAssertEqual(Cleanup.cleanText(long)?.count, 200)
    }

    func testSecretFilter() {
        for secret in ["Card 4111 1111 1111 1111", "SSN 123-45-6789", "Account 123456789", "Phone 555-123-4567 9",
                       "Password is hunter2", "Uses PASSCODE 1234", "Shared an API key once", "Key sk-abcdefghijklmnop1234",
                       "AWS AKIAABCDEFGHIJKLMNOP", "Token ghp_abcdefghijklmnopqrstu"] {
            XCTAssertTrue(Cleanup.looksSecret(secret), secret)
        }
        for fine in ["Ran 5k in 2024", "Has 2 cats and 1 dog", "Born 1990-01-01", "Uses a skeleton key", "sk-short"] {
            XCTAssertFalse(Cleanup.looksSecret(fine), fine)
        }
    }

    func testCap() throws {
        let facts = (0..<2050).map { #"{"text":"Fact number \#($0) here"}"# }.joined(separator: ",")
        let r = try clean(facts)
        XCTAssertEqual(r.facts.count, 2000)
        XCTAssertEqual(r.overCap, 50)
    }

    func testMemoryAccessFiltering() throws {
        let r = try clean(#"{"text":"A b"}"#, extra: #""memory_access":["saved_memory","browsing_history","Past_Chats","saved_memory"],"#)
        XCTAssertEqual(r.memoryAccess, [.saved_memory, .past_chats])
    }

    func testAllSecretsIsZeroFacts() {
        XCTAssertThrowsError(try clean(#"{"text":"Password is hunter2"}"#)) { XCTAssertEqual($0 as? ParseError, .zeroFacts) }
    }
}

final class NamesTests: XCTestCase {
    func testMatching() {
        let r = ServiceRegistry.shared
        let cases: [(String, String)] = [
            ("ChatGPT", "chatgpt"), ("OpenAI's ChatGPT", "chatgpt"), ("GPT-5", "chatgpt"), ("Claude", "claude"),
            ("Anthropic", "claude"), ("Google Gemini", "gemini"), ("Bard", "gemini"), ("Grok", "grok"), ("xAI", "grok"),
            ("SpaceXSI", "grok"), ("Microsoft Copilot", "copilot"), ("Microsoft Copilot (GPT-based)", "copilot"),
            ("Muse", "muse"), ("Muse from Meta", "muse"), ("Meta Muse (Muse Spark)", "muse"),
            ("Meta AI", "other:meta-ai"), // a different Meta product, with its own settings
            ("Museum guide bot", "other:museum-guide-bot"), ("Metabot", "other:metabot"), ("Le Chat", "other:le-chat"),
        ]
        for (name, key) in cases { XCTAssertEqual(r.match(name).key, key, name) }
        XCTAssertEqual(r.match("Le Chat").label, "Le Chat")
        XCTAssertEqual(r.match("chat gpt").label, "ChatGPT")
    }

    func testSlug() {
        XCTAssertEqual(ServiceRegistry.slug("Le Chat"), "le-chat")
        XCTAssertEqual(ServiceRegistry.slug("  Mistral -- AI!! "), "mistral-ai")
    }
}

final class NormalizeTests: XCTestCase {
    func testVectors() {
        let vectors: [(String, String, String)] = [
            ("Prefers short, direct answers", "prefers short direct answers", "f_1cb3pao"),
            ("Prefers short, direct answers.", "prefers short direct answers", "f_1cb3pao"),
            ("Training for a half marathon", "training for a half marathon", "f_knbfu2"),
            ("Comfortable with Python", "comfortable with python", "f_1y84f39"),
            ("Has a cat named Biscuit", "has a cat named biscuit", "f_5d2squ"),
            ("Café au lait lover", "cafe au lait lover", "f_j1p0c6"),
        ]
        for (text, key, id) in vectors {
            XCTAssertEqual(Normalize.factKey(text), key, text)
            XCTAssertEqual(Normalize.factId(forKey: key), id, text)
        }
    }

    func testPrefixAndEmpty() {
        XCTAssertEqual(Normalize.factKey("The user likes tea"), "likes tea")
        XCTAssertEqual(Normalize.factKey("User likes tea"), "likes tea")
        XCTAssertEqual(Normalize.factKey("  ...  "), "")
    }
}

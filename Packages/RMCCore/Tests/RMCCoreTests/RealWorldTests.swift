import Foundation
import XCTest
@testable import RMCCore

/// Phase 2, sections 6.4 and 6.5: the real-world corpus (written by scripts/make-corpus.py), fuzzing
/// and performance.
final class RealWorldTests: XCTestCase {
    static func url(_ name: String) -> URL {
        let parts = name.split(separator: ".")
        let found = Bundle.module.url(forResource: String(parts[0]), withExtension: String(parts[1]), subdirectory: "Fixtures/realworld")
            ?? Bundle.module.url(forResource: String(parts[0]), withExtension: String(parts[1]), subdirectory: "realworld")
        guard let found else { fatalError("Missing corpus file \(name)") }
        return found
    }

    static func text(_ name: String) -> String {
        String(decoding: (try? Data(contentsOf: url(name))) ?? Data(), as: UTF8.self)
    }

    static var expected: [[String: Any]] {
        let data = try! Data(contentsOf: url("expected.json"))
        return try! JSONSerialization.jsonObject(with: data) as! [[String: Any]]
    }

    func outcomeName(_ outcome: ImportOutcome) -> String {
        switch outcome {
        case .ok: return "ok"
        case .partial: return "partial"
        case .plainList: return "plainList"
        case .refusal: return "refusal"
        case .failure(let error): return "failure:\(error)"
        }
    }

    func testCorpus() throws {
        let cases = Self.expected
        XCTAssertGreaterThanOrEqual(cases.count, 50)
        for e in cases {
            let file = e["file"] as! String
            let chip = e["chip"] as! String
            let paste = Self.text(file)
            let label = ServiceRegistry.shared.label(for: chip)
            let outcome = Importer.read(paste, pickedKey: chip, pickedLabel: label)
            XCTAssertEqual(outcomeName(outcome), e["outcome"] as? String, file)

            if case .refusal(let key, _) = outcome, let ai = e["ai"] as? String {
                XCTAssertEqual(key, ai, file)
            }
            guard let p = outcome.prepared else { continue }
            let r = p.reply
            let texts = r.facts.map(\.text)
            func fact(_ text: String) -> CleanFact? { r.facts.first { $0.text == text } }

            if let ai = e["ai"] as? String { XCTAssertEqual(p.aiKey, ai, file) }
            if let complete = e["complete"] as? Bool { XCTAssertEqual(r.complete, complete, file) }
            if let count = e["factCount"] as? Int { XCTAssertEqual(r.facts.count, count, file) }
            XCTAssertEqual(r.skippedSecrets, e["skipped"] as? Int ?? 0, "\(file) skipped")
            XCTAssertEqual(r.mergedRepeats, e["merged"] as? Int ?? 0, "\(file) merged")
            XCTAssertEqual(r.droppedPlaceholders, e["placeholders"] as? Int ?? 0, "\(file) placeholders")
            XCTAssertEqual(r.overCap, e["overCap"] as? Int ?? 0, "\(file) overCap")
            XCTAssertEqual(p.mismatch, e["mismatch"] as? Bool ?? false, "\(file) mismatch")
            if let first = e["firstTexts"] as? [String] { XCTAssertEqual(Array(texts.prefix(first.count)), first, file) }
            if let access = e["memoryAccess"] as? [String] { XCTAssertEqual(r.memoryAccess.map(\.rawValue), access, file) }
            if let contains = e["contains"] as? String { XCTAssertTrue(texts.contains(contains), "\(file): \(texts)") }
            if let max = e["maxTextLength"] as? Int {
                XCTAssertEqual(texts.first?.count, max, file)
                XCTAssertTrue(texts.allSatisfy { $0.count <= max }, file)
            }
            for (text, value) in e["categoriesOf"] as? [String: String] ?? [:] {
                XCTAssertEqual(fact(text)?.category.rawValue, value, "\(file): \(text)")
            }
            for (text, value) in e["basisOf"] as? [String: String] ?? [:] {
                XCTAssertEqual(fact(text)?.basis.rawValue, value, "\(file): \(text)")
            }
            for (text, value) in e["sourceOf"] as? [String: String] ?? [:] {
                XCTAssertEqual(fact(text)?.source.rawValue, value, "\(file): \(text)")
            }
            if let setup = e["setup"] as? String {
                var vault = Vault(now: day())
                try vault.importReply(Fixture.text(setup), pickedKey: chip, now: day())
                XCTAssertEqual(vault.importPlan(for: chip), .continuePart, file)
                let result = vault.apply(p, now: day(1))
                XCTAssertEqual(result.plan, .continuePart, file)
                XCTAssertEqual(vault.imports.count, 1, file)
                XCTAssertEqual(vault.imports[0].complete, e["complete"] as? Bool, file)
                if let after = e["factsAfterApply"] as? Int { XCTAssertEqual(vault.visibleFacts.count, after, file) }
            }
            if e["stableIds"] as? Bool == true {
                var a = Vault(now: day()), b = Vault(now: day(3))
                a.apply(p, now: day())
                b.apply(try Importer.prepare(paste, pickedKey: chip, pickedLabel: label), now: day(3))
                XCTAssertEqual(Set(a.facts.keys), Set(b.facts.keys), file)
                XCTAssertEqual(a.facts.count, r.facts.count, file)
            }
        }
    }

    /// Andrew's redacted real replies (docs/REAL-AI-TEST.md). Each must read as something other than a failure.
    func testRedactedRealReplies() throws {
        let dir = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/real-redacted")
        let alt = Bundle.module.resourceURL!.appendingPathComponent("real-redacted")
        let folder = FileManager.default.fileExists(atPath: dir.path) ? dir : alt
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".txt") }.sorted()
        print("Redacted real replies: \(files.count)")
        for file in files {
            let paste = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            let ai = String(file.prefix { $0 != "-" })
            let key = ServiceRegistry.shared.isKnown(ai) ? ai : "chatgpt"
            let outcome = Importer.read(paste, pickedKey: key, pickedLabel: ServiceRegistry.shared.label(for: key))
            if case .failure(let error) = outcome { XCTFail("\(file): \(error)") }
        }
    }

    func testRefusalAndTemplateMessages() {
        XCTAssertEqual(Importer.refusalMessage(aiKey: "chatgpt", aiLabel: "ChatGPT"),
                       "ChatGPT says it doesn't have a memory of you. Turn on memory in ChatGPT (Settings › Memory, or Settings › Personalization › Memory in older versions), or chat with it a little first, then try again.")
        XCTAssertEqual(Importer.refusalMessage(aiKey: "other:le-chat", aiLabel: "Le Chat"),
                       "Le Chat says it doesn't have a memory of you. Turn on memory in Le Chat (its settings), or chat with it a little first, then try again.")
        XCTAssertEqual(Importer.templateMessage(aiLabel: "Gemini"),
                       "Gemini sent back the blank template instead of facts. Paste the prompt again in a new chat.")
    }

    func testPlaceholdersAreCountedAndTheAIPlaceholderIsIgnored() throws {
        let paste = #"{"ai": "<your product name, e.g. ChatGPT>", "facts": [{"text": "<short phrase>"}, {"text": "Short phrase"}, {"text": "Likes tea"}]}"#
        let p = try Importer.prepare(paste, pickedKey: "claude", pickedLabel: "Claude")
        XCTAssertEqual(p.aiKey, "claude")
        XCTAssertEqual(p.reply.facts.map(\.text), ["Likes tea"])
        XCTAssertEqual(p.reply.droppedPlaceholders, 2)
    }

    func testPlainListWithRefusalWordingNotesIt() {
        let paste = "I don't have memory of past chats, but from this conversation:\n- Likes tea\n- Plays chess"
        guard case .plainList(let p) = Importer.read(paste, pickedKey: "claude", pickedLabel: "Claude") else {
            return XCTFail("expected a plain list")
        }
        XCTAssertTrue(p.reply.refusalNoted)
        XCTAssertEqual(p.reply.facts.count, 2)
    }

    func testDamagedAndCutRepliesArePartial() {
        let cut = Importer.read("```json\n{\"ai\": \"ChatGPT\", \"facts\": [{\"text\": \"Likes jazz\"}, {\"text\": \"Plays ch",
                                pickedKey: "claude", pickedLabel: "Claude")
        guard case .partial(let p) = cut else { return XCTFail("\(cut)") }
        XCTAssertEqual(p.aiKey, "chatgpt")
        XCTAssertFalse(p.reply.complete)
        XCTAssertEqual(p.reply.facts.map(\.text), ["Likes jazz"])
        let damaged = Importer.read(#"{"facts": [{"text": "Likes jazz"}, {"text": "Plays chess"} "complete": true"#,
                                    pickedKey: "claude", pickedLabel: "Claude")
        guard case .partial(let d) = damaged else { return XCTFail("\(damaged)") }
        XCTAssertTrue(d.reply.complete)
        XCTAssertEqual(d.reply.facts.count, 2)
    }

    func testOrderedObjectsKeepKeyOrder() throws {
        let value = try XCTUnwrap(JSONValue.parse(#"{"zeta": 1, "alpha": {"b": 2, "a": 3}, "mid": [1, 2]}"#))
        XCTAssertEqual(value.objectValue?.keys, ["zeta", "alpha", "mid"])
        XCTAssertEqual(value["alpha"]?.objectValue?.keys, ["b", "a"])
        XCTAssertEqual(JSONValue.parse(#""🎉""#), .string("🎉"))
        XCTAssertNil(JSONValue.parse(#"{"a": 1,}"#))
        XCTAssertNil(JSONValue.parse(String(repeating: "[", count: 5000) + String(repeating: "]", count: 5000)))
    }

    // MARK: Robustness (6.5)

    /// SplitMix64: small, fast and the same on every platform.
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    /// Static, so other test classes can use it without making a test case (which Linux's XCTest can't do).
    static func checkInvariants(_ paste: String, _ label: String) {
        guard let p = Importer.read(paste, pickedKey: "chatgpt", pickedLabel: "ChatGPT").prepared else { return }
        var keys = Set<String>()
        for f in p.reply.facts {
            XCTAssertFalse(f.text.isEmpty, label)
            XCTAssertLessThanOrEqual(f.text.count, Cleanup.maxTextLength, label)
            XCTAssertFalse(Cleanup.looksSecret(f.text), label)
            let key = Normalize.factKey(f.text)
            XCTAssertFalse(key.isEmpty, label)
            XCTAssertTrue(keys.insert(key).inserted, "\(label): repeated key \(key)")
        }
        XCTAssertLessThanOrEqual(p.reply.facts.count, Cleanup.maxFactsPerImport, label)
    }

    func testFuzz() {
        let seed = UInt64(ProcessInfo.processInfo.environment["RMC_FUZZ_SEED"] ?? "") ?? 20_261_205
        print("Fuzz seed: \(seed) (set RMC_FUZZ_SEED to repeat another run)")
        var rng = Seeded(state: seed)
        var bases = ["chatgpt.json", "claude.json", "gemini.json", "grok-part1.json", "broken-reply.txt"].map(Fixture.text)
        for e in Self.expected {
            let text = Self.text(e["file"] as! String)
            if text.utf8.count < 6000 { bases.append(text) }
        }
        let inserts: [Character] = ["{", "}", "[", "]", ",", ":", "\"", "\u{201C}", "\u{201D}", "'", "\n"]
        let started = Date()
        var slowest = 0.0

        func run(_ paste: String, _ label: String) {
            let t0 = Date()
            Self.checkInvariants(paste, label)
            let took = Date().timeIntervalSince(t0)
            slowest = max(slowest, took)
            XCTAssertLessThan(took, 0.25, "\(label) took \(took) s")
        }

        for n in 0..<5000 {
            var chars = Array(bases[Int.random(in: 0..<bases.count, using: &rng)])
            for _ in 0..<Int.random(in: 1...3, using: &rng) {
                guard !chars.isEmpty else { break }
                let at = Int.random(in: 0..<chars.count, using: &rng)
                switch Int.random(in: 0..<4, using: &rng) {
                case 0: chars = Array(chars[..<at])
                case 1: chars.remove(at: at)
                case 2: chars.insert(inserts[Int.random(in: 0..<inserts.count, using: &rng)], at: at)
                default:
                    let end = min(chars.count, at + Int.random(in: 1...200, using: &rng))
                    chars.insert(contentsOf: chars[at..<end], at: end)
                }
            }
            run(String(chars), "mutation \(n)")
        }
        let ranges: [ClosedRange<UInt32>] = [0x20...0x7E, 0x20...0x7E, 0xA0...0x24F, 0x2000...0x206F, 0x3040...0x30FF, 0x0600...0x06FF, 0x1F300...0x1F64F, 0x0...0x1F]
        for n in 0..<500 {
            var s = String.UnicodeScalarView()
            for _ in 0..<Int.random(in: 0...600, using: &rng) {
                let range = ranges[Int.random(in: 0..<ranges.count, using: &rng)]
                if let scalar = Unicode.Scalar(UInt32.random(in: range, using: &rng)) { s.append(scalar) }
            }
            run(String(s), "random \(n)")
        }
        let total = Date().timeIntervalSince(started)
        print("Fuzz: 5,500 cases in \(String(format: "%.1f", total)) s, slowest \(String(format: "%.0f", slowest * 1000)) ms")
        XCTAssertLessThan(total, 60)
    }

    func testHugeReplyIsFast() {
        let paste = Self.text("47-huge.txt")
        let t0 = Date()
        let outcome = Importer.read(paste, pickedKey: "chatgpt", pickedLabel: "ChatGPT")
        let took = Date().timeIntervalSince(t0)
        print("Huge reply: \(String(format: "%.2f", took)) s")
        XCTAssertLessThan(took, 2)
        XCTAssertEqual(outcome.prepared?.reply.facts.count, 2000)
    }
}

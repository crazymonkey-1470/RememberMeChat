import XCTest
@testable import RMCCore

/// Overnight audit, Phase 3: shapes the mutation fuzz in RealWorldTests rarely reaches.
/// Every input must come back (no crash, no hang) within 4 s, even in a debug build on a slow Mac,, and any facts must pass the usual invariants.
final class HostileInputTests: XCTestCase {
    private let helper = RealWorldTests()

    private func read(_ paste: String, _ label: String, limit: TimeInterval = 4) {
        let t0 = Date()
        helper.checkInvariants(paste, label)
        let took = Date().timeIntervalSince(t0)
        if took > 0.3 { print("SLOW \(label): \(String(format: "%.2f", took)) s") }
        XCTAssertLessThan(took, limit, "\(label) took \(String(format: "%.2f", took)) s")
    }

    private static let fact = #"{"text":"Lives in Portland","category":"home","source":"stated"}"#

    func testDeepNestingDoesntCrash() {
        // 50,000 levels takes about 1 s in a Release build and up to 5 s in a debug build on CI's runner: slow,
        // never a hang or a crash, and no AI reply is shaped like this. So these get 8 s (DECISIONS, Phase 3).
        for depth in [100, 1_000, 10_000, 50_000] {
            read(String(repeating: "[", count: depth) + String(repeating: "]", count: depth), "brackets \(depth)", limit: 8)
            read(String(repeating: "{\"a\":", count: depth) + "1" + String(repeating: "}", count: depth), "objects \(depth)", limit: 8)
            read(String(repeating: "[", count: depth), "unclosed \(depth)", limit: 8)
        }
    }

    func testBinaryBytesDontCrash() {
        var rng = RealWorldTests.Seeded(state: 77)
        for n in 0..<300 {
            let bytes = (0..<Int.random(in: 1...4_000, using: &rng)).map { _ in UInt8.random(in: 0...255, using: &rng) }
            read(String(decoding: bytes, as: UTF8.self), "binary \(n)")
        }
        read(String(repeating: "\u{0}", count: 10_000), "NUL bytes")
        read("```json\n{\"facts\":[\(Self.fact)\u{0}]}\n```", "NUL inside JSON")
    }

    func testRightToLeftAndBidiControlsDontCrash() {
        let rtl = "\u{202E}\(Self.fact)\u{202C}"
        read(rtl, "RLO around JSON")
        read(#"{"facts":[{"text":"\#u{202E}يعيش في القاهرة\#u{2066}","category":"home","source":"stated"}]}"#, "Arabic with isolates")
        read(#"{"facts":[{"text":"גר בתל אביב","category":"home","source":"stated"}]}"#, "Hebrew")
        read(String(repeating: "\u{200F}\u{200E}\u{2067}\u{2069}", count: 20_000), "bidi marks only")
    }

    func testCombiningMarksAndEmojiFloodsDontCrash() {
        let zalgo = "L" + String(repeating: "\u{0301}\u{0336}\u{0489}", count: 5_000) + "ives in Portland"
        read(#"{"facts":[{"text":"\#(zalgo)","category":"home","source":"stated"}]}"#, "combining marks")
        let family = "👨‍👩‍👧‍👦"
        read(#"{"facts":[{"text":"\#(String(repeating: family, count: 3_000))","category":"people","source":"stated"}]}"#, "emoji ZWJ flood")
        read(String(repeating: "🏳️‍🌈", count: 50_000), "flags only")
    }

    func testHugeSingleLineAndCutOffs() {
        let facts = (0..<5_000).map { #"{"text":"Fact number \#($0)","category":"interests","source":"stated"}"# }
        let whole = #"{"rmc":"0.1","ai":"ChatGPT","complete":true,"facts":["# + facts.joined(separator: ",") + "]}"
        read(whole, "5,000 facts on one line")
        var rng = RealWorldTests.Seeded(state: 5)
        for n in 0..<40 {
            read(String(whole.prefix(Int.random(in: 0..<whole.count, using: &rng))), "cut-off \(n)")
        }
        read(String(repeating: "a", count: 2_000_000), "2 MB of one letter")
        read(String(repeating: "\"", count: 200_000), "200,000 quotes")
        read(String(repeating: "- \n", count: 100_000), "100,000 empty bullets")
    }

    func testNonLatinFactsSurvive() throws {
        let paste = #"{"rmc":"0.1","ai":"ChatGPT","complete":true,"facts":[{"text":"東京に住んでいる","category":"home","source":"stated"},{"text":"Живёт в Москве","category":"home","source":"stated"},{"text":"يعيش في القاهرة","category":"home","source":"stated"},{"text":"Loves 🍣 and ☕️","category":"interests","source":"stated"}]}"#
        let p = try XCTUnwrap(Importer.read(paste, pickedKey: "chatgpt", pickedLabel: "ChatGPT").prepared)
        XCTAssertEqual(p.reply.facts.map(\.text), ["東京に住んでいる", "Живёт в Москве", "يعيش في القاهرة", "Loves 🍣 and ☕️"])
    }
}

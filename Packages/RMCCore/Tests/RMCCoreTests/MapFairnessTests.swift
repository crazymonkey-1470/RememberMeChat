import XCTest
@testable import RMCCore

/// The map's colors follow what each AI knows (Andrew, Dec 11: "ChatGPT knows more facts about me however Claude
/// appears more on the map").
final class MapFairnessTests: XCTestCase {
    /// How many dots each AI gets from the facts `drawnFacts` picks.
    private func dots(_ keys: [[String]], limit: Int = MapGeometry.maxDotsPerCategory) -> [String: Int] {
        var out: [String: Int] = [:]
        for i in MapGeometry.drawnFacts(keys, limit: limit) { for key in keys[i] { out[key, default: 0] += 1 } }
        return out
    }

    func testATopicThatFitsDrawsEverything() {
        let keys = Array(repeating: ["claude"], count: 10) + Array(repeating: ["chatgpt"], count: 6)
        XCTAssertEqual(MapGeometry.drawnFacts(keys), Array(0..<16))
    }

    func testTheAIAddedFirstNoLongerFillsATopic() {
        // Claude's 10 facts come first in the topic, ChatGPT's 30 after. Drawing the first 16 showed 10 Claude dots
        // and 6 ChatGPT dots: the AI that knows less showed more.
        let keys = Array(repeating: ["claude"], count: 10) + Array(repeating: ["chatgpt"], count: 30)
        let drawn = dots(keys)
        XCTAssertEqual(drawn.values.reduce(0, +), 16)
        XCTAssertEqual(drawn["chatgpt"], 12)
        XCTAssertEqual(drawn["claude"], 4)
    }

    func testEveryAIThatKnowsSomethingInATopicShows() {
        let keys = Array(repeating: ["chatgpt"], count: 60) + Array(repeating: ["claude"], count: 5) + [["gemini"], ["grok"]]
        let drawn = dots(keys)
        XCTAssertEqual(Set(drawn.keys), ["chatgpt", "claude", "gemini", "grok"])
        XCTAssertEqual(drawn["gemini"], 1)
        XCTAssertEqual(drawn["grok"], 1)
        XCTAssertGreaterThan(drawn["chatgpt"]!, drawn["claude"]!)
    }

    func testSharesFollowWhatEachAIKnows() {
        // 50 / 30 / 20 across three AIs, some facts shared: each AI's share of the dots is close to its share of facts.
        var keys: [[String]] = []
        keys += Array(repeating: ["gemini"], count: 15)
        keys += Array(repeating: ["claude"], count: 25)
        keys += Array(repeating: ["chatgpt"], count: 45)
        keys += Array(repeating: ["chatgpt", "claude", "gemini"], count: 5)
        let total = ["chatgpt": 50.0, "claude": 30.0, "gemini": 20.0]
        let drawn = dots(keys, limit: 20)
        let all = Double(drawn.values.reduce(0, +))
        for (key, known) in total {
            XCTAssertEqual(Double(drawn[key] ?? 0) / all, known / 100, accuracy: 0.08, key)
        }
    }

    func testPickedFactsKeepTheirOrder() {
        let keys = (0..<40).map { $0 % 3 == 0 ? ["claude"] : ["chatgpt"] }
        let picked = MapGeometry.drawnFacts(keys)
        XCTAssertEqual(picked, picked.sorted())
        XCTAssertEqual(Set(picked).count, 16)
    }

    func testFactsWithNoAICountAsOther() {
        let keys: [[String]] = Array(repeating: [], count: 20) + [["claude"]]
        let drawn = dots(keys.map { $0.isEmpty ? ["other"] : $0 })
        XCTAssertEqual(drawn["claude"], 1)
        XCTAssertEqual(MapGeometry.drawnFacts(keys).count, 16)
    }

    func testDotsNeverOverlap() {
        for n in 1...9 {
            let dots = MapGeometry.dots(count: n)
            XCTAssertEqual(dots.count, n)
            for i in dots.indices {
                for j in dots.indices where j > i {
                    let dx = dots[i].offset.x - dots[j].offset.x, dy = dots[i].offset.y - dots[j].offset.y
                    XCTAssertGreaterThanOrEqual((dx * dx + dy * dy).squareRoot(), dots[i].radius + dots[j].radius,
                                                "\(n) dots: \(i) and \(j) overlap")
                }
            }
        }
    }

    func testCrowdedClustersKeepPositiveDotsInsideTheirBox() {
        // Custom AI names allow more than the six built-in services to share a fact.
        for n in [16, 64, 160, 200, 1_000] {
            let dots = MapGeometry.dots(count: n)
            XCTAssertEqual(dots.count, n)
            for i in dots.indices {
                let dot = dots[i], other = dots[(i + 1) % n]
                XCTAssertGreaterThan(dot.radius, 0, "\(n) providers")
                XCTAssertLessThanOrEqual(hypot(dot.offset.x, dot.offset.y) + dot.radius,
                                         MapGeometry.clusterBox + 0.000_001, "\(n) providers")
                XCTAssertGreaterThanOrEqual(hypot(dot.offset.x - other.offset.x, dot.offset.y - other.offset.y),
                                            dot.radius + other.radius)
                if dot.radius <= 0 { break }
            }
        }
    }

    func testSamplingCountsAParticularAIOncePerFact() {
        let normal = [["b"], ["a"], ["a", "b"], ["a"], ["b"], ["c"]]
        let repeated = [["b"], ["a", "a", "a"], ["a", "b", "a"], ["a"], ["b"], ["c"]]
        for limit in 0...normal.count {
            XCTAssertEqual(MapGeometry.drawnFacts(repeated, limit: limit),
                           MapGeometry.drawnFacts(normal, limit: limit), "limit \(limit)")
        }
    }

    /// The map's sample: every fact fits, so every AI's dots match its count exactly.
    func testTheSampleMapShowsEveryFact() {
        let v = SamplePerson.vault(now: Date(timeIntervalSince1970: 1_780_000_000))
        var drawn: [String: Int] = [:]
        for group in v.mapGroups() {
            let keys = group.facts.map { v.aiKeys(of: $0) }
            for i in MapGeometry.drawnFacts(keys) { for key in keys[i] { drawn[key, default: 0] += 1 } }
        }
        for key in v.importedAIs {
            XCTAssertEqual(drawn[key], v.visibleFacts.filter { $0.isReported(by: key) }.count, key)
        }
    }

    /// The profile lists every topic on its own; the map puts project facts under Work and the sensitive ones in
    /// Sensitive Info (Dec 12).
    func testTheProfileListsEveryTopic() throws {
        var v = Vault(now: Date(timeIntervalSince1970: 1_780_000_000))
        let facts = RMCCore.Category.allCases.map { #"{"text":"Fact about \#($0.rawValue)","category":"\#($0.rawValue)","basis":"stated"}"# }
            .joined(separator: ",")
        try v.importReply("{\"ai\":\"Claude\",\"facts\":[\(facts)]}", pickedKey: "claude", now: Date(timeIntervalSince1970: 1_780_000_000))
        XCTAssertEqual(v.topicGroups().map(\.id), RMCCore.Category.allCases.map(\.rawValue))
        XCTAssertEqual(v.mapGroups().map(\.id), ["identity", "work", "skills", "sensitive", "goals", "preferences", "interests", "other"])
    }
}

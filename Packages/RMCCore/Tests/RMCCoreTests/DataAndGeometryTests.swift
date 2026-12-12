import XCTest
@testable import RMCCore

final class DataFileTests: XCTestCase {
    func strings(_ value: JSONValue, path: String = "", into out: inout [(String, String)]) {
        switch value {
        case .string(let s): out.append((path, s))
        case .array(let a): for (i, v) in a.enumerated() { strings(v, path: "\(path)[\(i)]", into: &out) }
        case .object(let o): for (k, v) in o { strings(v, path: "\(path).\(k)", into: &out) }
        default: break
        }
    }

    func load(_ name: String) throws -> JSONValue {
        let url = try XCTUnwrap(Resources.url(name, "json", "data"))
        return try XCTUnwrap(JSONValue.parse(String(decoding: Data(contentsOf: url), as: UTF8.self)))
    }

    /// WCAG contrast ratio between two "#RRGGBB" colors.
    static func contrast(_ a: String, _ b: String) -> Double {
        func luminance(_ hex: String) -> Double {
            let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
            let c = [(v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF].map { channel -> Double in
                let s = Double(channel) / 255
                return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    func testServicesFile() throws {
        let reg = ServiceRegistry.shared
        XCTAssertEqual(reg.lastVerified, "2026-12-05")
        XCTAssertEqual(reg.known.map(\.key), ["chatgpt", "claude", "gemini", "grok", "copilot", "muse"])
        for s in reg.services {
            XCTAssertTrue(s.sources.contains { $0.url.hasPrefix("https://") }, s.key)
            XCTAssertNotNil(s.color.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression), s.key)
            // Light mode (Dec 11): every AI has its own light color, and its dots keep 3:1 against the light
            // background and white cards (WCAG non-text contrast).
            let light = try XCTUnwrap(s.colorLight, s.key)
            XCTAssertNotNil(light.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression), s.key)
            XCTAssertEqual(reg.colorLight(for: s.key), light)
            for ground in ["#F4F6F9", "#FFFFFF"] {
                XCTAssertGreaterThanOrEqual(Self.contrast(light, ground), 3, "\(s.key) on \(ground)")
            }
        }
        // No two AIs share a light color.
        XCTAssertEqual(Set(reg.services.compactMap(\.colorLight)).count, reg.services.count)
        for source in reg.general.sources { XCTAssertTrue(source.url.hasPrefix("https://")) }
        var all: [(String, String)] = []
        strings(try load("services"), into: &all)
        let other = reg.services.firstIndex { $0.key == "other" }!
        for (path, s) in all {
            if path == ".services[\(other)].company" || path == ".services[\(other)].website" { continue }
            XCTAssertFalse(s.trimmingCharacters(in: .whitespaces).isEmpty, "Empty string at \(path)")
        }
        XCTAssertEqual(reg.info(for: "other:le-chat").key, "other")
        XCTAssertEqual(reg.info(for: "chatgpt").request.email, "dsar@openai.com")
    }

    func testJurisdictionsFile() throws {
        let reg = JurisdictionRegistry.shared
        XCTAssertEqual(reg.lastVerified, "2026-12-05")
        // Iowa and Utah have their own entries (fix/trust 2j).
        XCTAssertEqual(reg.jurisdictions.map(\.id), ["us-nj", "us-ca", "us-ia", "us-ut", "us-state", "us-none", "eu", "uk", "other"])
        var all: [(String, String)] = []
        strings(try load("jurisdictions"), into: &all)
        for (path, s) in all { XCTAssertFalse(s.trimmingCharacters(in: .whitespaces).isEmpty, "Empty string at \(path)") }
        for j in reg.jurisdictions {
            for url in j.sources { XCTAssertTrue(url.hasPrefix("https://"), j.id) }
            if let url = j.complaint.url { XCTAssertTrue(url.hasPrefix("https://"), j.id) }
        }
        XCTAssertEqual(reg.jurisdiction("us-state")?.appeal.typical, true)
        XCTAssertTrue(reg.usStates.contains("Vermont"))
        XCTAssertTrue(reg.usStates.contains("Texas"))
    }
}

final class PromptTests: XCTestCase {
    func testPromptsMatchBrief() {
        XCTAssertEqual(Prompts.master, """
        I'm exporting everything you know about me into a file I own.

        Use every source you can actually access: saved memories (and any memory summary), custom instructions, past chats you can reference, apps and accounts connected to you (like search history), and this conversation.

        Rules:
        1. Include everything you have, down to small preferences. Never invent or guess to fill gaps.
        2. Mark each fact "stated" if I told you, or "inferred" if you concluded it yourself.
        3. Leave out passwords, keys, account or ID numbers, and anything confidential about my employer or its clients. Describe my job in general terms only.
        4. One fact per item, as a short phrase under 15 words.
        5. scope is "work" for facts about my job, "personal" for everything else.
        6. In memory_access, list only the sources you actually used.
        7. If you run out of room, set "complete" to false. When I say "continue", send the rest in the same format.
        8. since is when you first learned the fact, as "YYYY-MM", or "YYYY" if you only know the year. If you can't tell, write "unknown". Never guess a date.
        9. mentions is how often it has come up: "once", "a few times" or "often". If you can't tell, write "unknown".

        Reply with ONLY one JSON code block, nothing before or after it:

        {
          "rmc": "0.1",
          "ai": "<your product name, e.g. ChatGPT>",
          "memory_access": ["<saved_memory | custom_instructions | past_chats | connected_apps | this_chat>"],
          "complete": true,
          "facts": [
            {
              "text": "<short phrase>",
              "category": "<identity | work | skills | projects | goals | preferences | people | interests | values | health | other>",
              "scope": "<personal | work>",
              "basis": "<stated | inferred>",
              "source": "<saved_memory | custom_instructions | past_chats | connected_apps | this_chat>",
              "since": "<YYYY-MM | YYYY | unknown>",
              "mentions": "<once | a few times | often | unknown>"
            }
          ]
        }
        """)
        XCTAssertEqual(Prompts.forgetTemplate, """
        Please delete the following from your memory of me. They're either wrong or things I don't want you to keep:

        {{FACTS}}

        After deleting them, tell me which ones you deleted and which ones you couldn't. Don't save anything new to your memory about this request.
        """)
        XCTAssertEqual(Prompts.mergeTemplate, """
        I'm tidying a list of facts about me that I collected from several AI assistants. Some of them say the same thing in different words.

        Group the IDs of facts that mean the same thing.

        Rules:
        1. Only group facts that truly say the same thing about me. If you're unsure, leave them apart.
        2. Each ID goes in at most one group. Leave out facts that have no match.
        3. Use only the IDs listed below. Don't rewrite, add or remove any facts.

        Reply with ONLY one JSON code block, nothing before or after it:

        {
          "rmc_merge": "0.1",
          "groups": [["<id>", "<id>"]]
        }

        Facts:
        {{FACTS}}
        """)
        XCTAssertEqual(Prompts.master.split(separator: "\n", omittingEmptySubsequences: false).count, 34)
    }

    func testMasterPromptRoundTrip() throws {
        // The master prompt's example block parses as a reply shape (with placeholders).
        let json = String(Prompts.master[Prompts.master.firstIndex(of: "{")!...])
        XCTAssertNotNil(JSONValue.parse(json))
    }

    func testFill() {
        XCTAssertEqual(Prompts.fill("a {{FACTS}} b", facts: "x\ny"), "a x\ny b")
        XCTAssertTrue(Prompts.merge(lines: ["f1: Likes tea", "f2: Enjoys tea"]).hasSuffix("Facts:\nf1: Likes tea\nf2: Enjoys tea"))
    }
}

final class GeometryTests: XCTestCase {
    func input(_ names: [String], facts: Int = 2) -> [MapCategoryInput] {
        names.map { name in
            MapCategoryInput(id: name, pillSize: MapSize(width: 7 * Double(name.count) + 40, height: 44),
                             facts: (0..<facts).map { MapFactInput(id: "\(name)\($0)", aiCount: 1 + $0 % 4) })
        }
    }

    func assertNoOverlaps(_ layout: MapLayout, file: StaticString = #filePath, line: UInt = #line) {
        for (i, a) in layout.pills.enumerated() {
            XCTAssertFalse(a.rect.intersects(MapGeometry.youRect), "\(a.id) overlaps You", file: file, line: line)
            XCTAssertGreaterThanOrEqual(a.rect.minX, MapGeometry.margin - 0.001, a.id, file: file, line: line)
            XCTAssertLessThanOrEqual(a.rect.maxX, MapGeometry.width - MapGeometry.margin + 0.001, a.id, file: file, line: line)
            XCTAssertGreaterThanOrEqual(a.rect.minY, MapGeometry.margin - 0.001, a.id, file: file, line: line)
            XCTAssertLessThanOrEqual(a.rect.maxY, MapGeometry.height - MapGeometry.margin + 0.001, a.id, file: file, line: line)
            for b in layout.pills[(i + 1)...] {
                XCTAssertFalse(a.rect.intersects(b.rect), "\(a.id) overlaps \(b.id)", file: file, line: line)
            }
        }
    }

    func testSixAngles() {
        let layout = MapGeometry.layout(input(["Work", "Skills", "Goals", "People", "Values", "Other"]))
        XCTAssertEqual(layout.pills.map(\.angle), [-90, -30, 30, 90, 150, 210])
        XCTAssertEqual(layout.pills[0].rect.center.x, 195, accuracy: 0.001)
        XCTAssertEqual(layout.pills[0].rect.center.y, 75, accuracy: 0.001)
        assertNoOverlaps(layout)
    }

    func testSampleHasNoOverlaps() {
        let names = ["Work", "Skills", "Goals", "Preferences", "People", "Interests", "Other"]
        let layout = MapGeometry.layout(input(names))
        XCTAssertEqual(layout.pills.count, 7)
        assertNoOverlaps(layout)
        // Without the ellipse (a circle of radius 100) Preferences and People would overlap.
        let p3 = MapRect(center: MapPoint(x: 195 + 100 * cos(64.2857 * .pi / 180), y: 175 + 100 * sin(64.2857 * .pi / 180)), size: MapSize(width: 117, height: 44))
        let p4 = MapRect(center: MapPoint(x: 195 + 100 * cos(115.714 * .pi / 180), y: 175 + 100 * sin(115.714 * .pi / 180)), size: MapSize(width: 82, height: 44))
        XCTAssertTrue(p3.intersects(p4))
    }

    func testEightCategoriesBySixteenFactsStayInside() {
        let names = ["Identity", "Work", "Skills", "Projects", "Goals", "Preferences", "People", "More"]
        let layout = MapGeometry.layout(input(names, facts: 20))
        XCTAssertEqual(layout.clusters.count, 8 * 16)
        assertNoOverlaps(layout)
        for c in layout.clusters {
            for d in c.dots {
                let x = c.point.x + d.offset.x, y = c.point.y + d.offset.y
                XCTAssertTrue(x - d.radius >= 0 && x + d.radius <= MapGeometry.width, c.factId)
                XCTAssertTrue(y - d.radius >= 0 && y + d.radius <= MapGeometry.height, c.factId)
            }
        }
    }

    func testSampleClustersStayOffPills() {
        let sample: [(String, Int)] = [("Work", 2), ("Skills", 2), ("Goals", 2), ("Preferences", 2), ("People", 1), ("Interests", 3), ("Other", 1)]
        // Default text size, and pills as wide as Dynamic Type xxLarge makes them.
        for (perChar, extra, height) in [(7.0, 40.0, 44.0), (9.5, 52.0, 48.0)] {
            let layout = MapGeometry.layout(sample.map { name, k in
                MapCategoryInput(id: name, pillSize: MapSize(width: perChar * Double(name.count) + extra, height: height),
                                 facts: (0..<k).map { MapFactInput(id: "\(name)\($0)", aiCount: 1 + $0 % 3) })
            })
            assertNoOverlaps(layout)
            for c in layout.clusters {
                for pill in layout.pills {
                    XCTAssertFalse(pill.rect.intersects(MapGeometry.box(c.point)), "\(c.factId) overlaps \(pill.id) at \(perChar)")
                }
            }
        }
    }

    /// Dec 12: "Sensitive Info", the longest pill, in Projects' place: the sample's map and the most a map can have
    /// (8 topics), at the default text size and as wide as Dynamic Type xxLarge makes the pills. At xxLarge it sat on
    /// Goals until overlaps the sideways pass leaves are pushed apart up and down.
    func testSensitiveInfoFitsWithTheOtherPills() {
        let sample: [(String, Int)] = [("Work", 2), ("Skills", 2), ("Sensitive Info", 1), ("Goals", 2), ("Preferences", 2), ("Interests", 3), ("Other", 1)]
        let full: [(String, Int)] = [("Identity", 3), ("Work", 6), ("Skills", 4), ("Sensitive Info", 16), ("Goals", 5),
                                     ("Preferences", 6), ("Interests", 8), ("Other", 11)]
        for topics in [sample, full] {
            for (perChar, extra, height) in [(7.0, 40.0, 44.0), (9.5, 52.0, 48.0)] {
                let layout = MapGeometry.layout(topics.map { name, k in
                    MapCategoryInput(id: name, pillSize: MapSize(width: perChar * Double(name.count) + extra, height: height),
                                     facts: (0..<k).map { MapFactInput(id: "\(name)\($0)", aiCount: 1 + $0 % 3) })
                })
                assertNoOverlaps(layout)
                for c in layout.clusters {
                    for pill in layout.pills {
                        XCTAssertFalse(pill.rect.intersects(MapGeometry.box(c.point)), "\(c.factId) overlaps \(pill.id) at \(perChar)")
                    }
                }
            }
        }
    }

    /// Every set of the map's topics (Dec 12), with 1, 4 and 16 facts each, at both pill sizes: no pill on another, on
    /// You or past the edge, and no fact's dots on a pill.
    func testEveryMixOfTheMapsTopicsFits() {
        let topics = ["Identity", "Work", "Skills", "Sensitive Info", "Goals", "Preferences", "Interests", "Other"]
        for mask in 1..<(1 << topics.count) {
            let names = topics.indices.filter { mask & (1 << $0) != 0 }.map { topics[$0] }
            for k in [1, 4, 16] {
                for (perChar, extra, height) in [(7.0, 40.0, 44.0), (9.5, 52.0, 48.0)] {
                    let layout = MapGeometry.layout(names.map { name in
                        MapCategoryInput(id: name, pillSize: MapSize(width: perChar * Double(name.count) + extra, height: height),
                                         facts: (0..<k).map { MapFactInput(id: "\(name)\($0)", aiCount: 1 + $0 % 3) })
                    })
                    assertNoOverlaps(layout)
                    for c in layout.clusters {
                        for pill in layout.pills where pill.rect.intersects(MapGeometry.box(c.point)) {
                            XCTFail("\(c.factId) on \(pill.id) with \(names), \(k) each, at \(perChar)")
                        }
                    }
                }
            }
        }
    }

    /// A layout the sideways pass settles isn't moved up or down: the sample of builds 3 to 5 is where it was.
    func testTheSecondPassLeavesSettledLayoutsAlone() {
        let layout = MapGeometry.layout(input(["Work", "Skills", "Goals", "Preferences", "People", "Interests", "Other"]))
        for (i, pill) in layout.pills.enumerated() {
            XCTAssertEqual(pill.rect.center.y, 175 + MapGeometry.pillRadiusY * sin(MapGeometry.pillAngle(i, of: 7) * .pi / 180),
                           accuracy: 0.001, pill.id)
        }
    }

    func testFactPlacement() {
        let one = MapGeometry.layout([MapCategoryInput(id: "a", pillSize: MapSize(width: 60, height: 44), facts: [MapFactInput(id: "x", aiCount: 1)]),
                                      MapCategoryInput(id: "b", pillSize: MapSize(width: 60, height: 44), facts: [])])
        // k = 1: at a − 0.42S where a = −90 and S = 180.
        let angle = (-90 - 0.42 * 180) * Double.pi / 180
        let expected = MapPoint(x: 195 + 150 * cos(angle), y: 175 + 150 * sin(angle))
        XCTAssertEqual(one.clusters[0].point.x, expected.x, accuracy: 0.001)
        XCTAssertEqual(one.clusters[0].point.y, expected.y, accuracy: 0.001)
    }

    func testDotClusters() {
        XCTAssertEqual(MapGeometry.dots(count: 1), [MapDot(offset: MapPoint(x: 0, y: 0), radius: 5.5)])
        XCTAssertEqual(MapGeometry.dots(count: 2).map(\.offset.x), [-5.5, 5.5])
        XCTAssertEqual(MapGeometry.dots(count: 3).map(\.offset.y), [-5.5, 4, 4])
        XCTAssertEqual(MapGeometry.dots(count: 5).count, 5)
        XCTAssertTrue(MapGeometry.dots(count: 4).allSatisfy { $0.radius == 4 })
    }

    func testDecoration() {
        XCTAssertEqual(MapGeometry.spokes().count, 12)
        XCTAssertEqual(MapGeometry.ring(radius: 62, phase: 0).count, 145)
        XCTAssertEqual(MapGeometry.netAcross(0).count, 64)
        XCTAssertEqual(MapGeometry.netDown(0).count, 36)
        XCTAssertEqual(MapGeometry.netOffset(time: 9), -60, accuracy: 0.001)
        XCTAssertEqual(MapGeometry.netOffset(time: 18), 0, accuracy: 0.001)
        XCTAssertEqual(MapGeometry.rippleScale(time: 3, delay: 0), 1.03, accuracy: 0.0001)
        XCTAssertEqual(MapGeometry.rippleScale(time: 6, delay: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(MapGeometry.rippleScale(time: 1, delay: 1.5), 1)
    }
}

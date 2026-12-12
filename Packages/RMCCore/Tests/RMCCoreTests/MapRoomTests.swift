import XCTest
@testable import RMCCore

/// The map fits more facts (Andrew, Dec 11: "keep what we have now for the map but fit more on the map"): a topic
/// isn't stopped at 16 dots, a big topic spreads into free room, and dots get smaller only when the map is full.
final class MapRoomTests: XCTestCase {
    private func input(_ counts: [(String, Int)]) -> [MapCategoryInput] {
        counts.map { name, k in
            MapCategoryInput(id: name, pillSize: MapSize(width: 7 * Double(name.count) + 52, height: 44),
                             facts: (0..<k).map { MapFactInput(id: "\(name)\($0)", aiCount: 1 + $0 % 3) })
        }
    }

    private let heavy = [("Work", 15), ("Skills", 12), ("Goals", 11), ("Preferences", 10), ("People", 8), ("Interests", 16), ("Other", 6)]

    /// No two clusters touch as drawn, and each is inside the map, outside the ring of pills and off every pill.
    private func assertRoomy(_ layout: MapLayout, stretch: Double, file: StaticString = #filePath, line: UInt = #line) {
        let apart = 2 * layout.box + MapGeometry.clusterGap
        for (i, a) in layout.clusters.enumerated() {
            XCTAssertTrue(MapGeometry.canHold(a.point, pills: layout.pills, box: layout.box, stretch: stretch), a.factId, file: file, line: line)
            for b in layout.clusters[(i + 1)...] {
                XCTAssertGreaterThanOrEqual(MapGeometry.drawnDistance(a.point, b.point, stretch: stretch), apart - 0.001,
                                            "\(a.factId) and \(b.factId) touch", file: file, line: line)
            }
            for d in a.dots {
                XCTAssertLessThanOrEqual((d.offset.x * d.offset.x + d.offset.y * d.offset.y).squareRoot() + d.radius, layout.box + 0.001,
                                         "\(a.factId) spills out of its cluster", file: file, line: line)
            }
        }
    }

    func testAHeavyUserFitsEverythingAtTheUsualSize() {
        // 78 facts, 15 and 16 in the biggest topics: more than the old 16-dot limit could keep apart.
        for stretch in [1.0, 1.45] {
            let layout = MapGeometry.layout(input(heavy), stretch: stretch)
            XCTAssertEqual(layout.clusters.count, 78)
            XCTAssertEqual(layout.box, MapGeometry.clusterBox)
            assertRoomy(layout, stretch: stretch)
        }
    }

    func testOneBigTopicSpreadsIntoFreeRoom() {
        var counts = heavy.map { ($0.0, 2) }
        counts[0].1 = 60
        let layout = MapGeometry.layout(input(counts))
        XCTAssertEqual(layout.clusters.filter { $0.categoryId == "Work" }.count, 60)
        XCTAssertEqual(layout.clusters.count, 72)
        assertRoomy(layout, stretch: 1)
    }

    func testAFullerMapUsesSmallerDots() {
        let doubled = heavy.map { ($0.0, $0.1 * 2) }
        let layout = MapGeometry.layout(input(doubled))
        XCTAssertEqual(layout.clusters.count, 156)
        XCTAssertLessThan(layout.box, MapGeometry.clusterBox)
        assertRoomy(layout, stretch: 1)
    }

    func testAFullMapTakesTurns() {
        // Far more than fits even with the smallest dots: every topic keeps a fair number, the smallest whole.
        let counts = heavy.map { ($0.0, $0.1 * 20) } + [("Tiny", 3)]
        let layout = MapGeometry.layout(input(counts))
        XCTAssertEqual(layout.box, MapGeometry.clusterBoxes.last)
        assertRoomy(layout, stretch: 1)
        var placed: [String: Int] = [:]
        for c in layout.clusters { placed[c.categoryId, default: 0] += 1 }
        XCTAssertEqual(placed["Tiny"], 3)
        let cut = counts.filter { placed[$0.0, default: 0] < $0.1 }.map { placed[$0.0, default: 0] }
        XCTAssertFalse(cut.isEmpty)
        XCTAssertLessThanOrEqual(cut.max()! - cut.min()!, 1, "topics that were cut short got turn about")
        XCTAssertGreaterThan(layout.clusters.count, 8 * 16, "more than the old limit of 16 a topic")
    }

    func testATallerMapHoldsMore() {
        let counts = heavy.map { ($0.0, $0.1 * 20) }
        let usual = MapGeometry.layout(input(counts), stretch: 1)
        let tall = MapGeometry.layout(input(counts), stretch: 1.45)
        assertRoomy(tall, stretch: 1.45)
        XCTAssertGreaterThan(tall.clusters.count, usual.clusters.count)
    }

    func testSmallTopicsKeepTheirUsualPlaces() {
        // The sample: each fact sits where it always has on the fact ring, or just beside it when a pill or a
        // neighbour is in the way.
        let sample = [("Work", 2), ("Skills", 2), ("Goals", 2), ("Preferences", 2), ("People", 1), ("Interests", 3), ("Other", 1)]
        let layout = MapGeometry.layout(input(sample))
        assertRoomy(layout, stretch: 1)
        XCTAssertEqual(layout.clusters.count, 13)
        let sector = 360.0 / 7
        for (i, (name, k)) in sample.enumerated() {
            for m in 0..<k {
                let usual = MapGeometry.ringPoint(angle: layout.pills[i].angle, sector: sector, m: m, k: k)
                let c = layout.clusters.first { $0.factId == "\(name)\(m)" }!
                XCTAssertLessThan(MapGeometry.drawnDistance(c.point, usual, stretch: 1), 30, c.factId)
            }
        }
    }

    func testDotsFitEveryClusterSize() {
        for box in MapGeometry.clusterBoxes {
            for n in 1...9 {
                let dots = MapGeometry.dots(count: n, box: box)
                XCTAssertEqual(dots.count, n)
                for (i, a) in dots.enumerated() {
                    XCTAssertLessThanOrEqual((a.offset.x * a.offset.x + a.offset.y * a.offset.y).squareRoot() + a.radius, box + 0.001)
                    for b in dots[(i + 1)...] {
                        let dx = a.offset.x - b.offset.x, dy = a.offset.y - b.offset.y
                        XCTAssertGreaterThanOrEqual((dx * dx + dy * dy).squareRoot(), a.radius + b.radius, "box \(box), \(n) dots")
                    }
                }
            }
        }
    }

    /// Custom AI names mean a fact can have any number of AIs. At every cluster size the dots stay above zero, inside
    /// the box and apart, well past the 157 where the radius used to go below zero (Codex review, Dec 11). Neighbours
    /// on the ring are the closest pair, so checking them covers every pair.
    func testCrowdedClustersKeepPositiveDotsInsideTheirBox() {
        for box in MapGeometry.clusterBoxes {
            for n in [4, 5, 6, 7, 8, 16, 64, 156, 157, 158, 160, 200, 1_000] {
                let dots = MapGeometry.dots(count: n, box: box)
                XCTAssertEqual(dots.count, n)
                for (i, dot) in dots.enumerated() {
                    let next = dots[(i + 1) % n]
                    XCTAssertGreaterThan(dot.radius, 0, "box \(box), \(n) AIs")
                    XCTAssertLessThanOrEqual(hypot(dot.offset.x, dot.offset.y) + dot.radius, box + 1e-9, "box \(box), \(n) AIs")
                    XCTAssertGreaterThanOrEqual(hypot(dot.offset.x - next.offset.x, dot.offset.y - next.offset.y),
                                                dot.radius + next.radius, "box \(box), \(n) AIs")
                }
                // No value is infinite or not a number, so nothing is drawn off the map.
                XCTAssertTrue(dots.allSatisfy { $0.radius.isFinite && $0.offset.x.isFinite && $0.offset.y.isFinite })
            }
        }
    }
}

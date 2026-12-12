import Foundation

public struct MapPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct MapSize: Sendable, Equatable {
    public var width: Double
    public var height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

public struct MapRect: Sendable, Equatable {
    public var center: MapPoint
    public var size: MapSize
    public init(center: MapPoint, size: MapSize) { self.center = center; self.size = size }

    public var minX: Double { center.x - size.width / 2 }
    public var maxX: Double { center.x + size.width / 2 }
    public var minY: Double { center.y - size.height / 2 }
    public var maxY: Double { center.y + size.height / 2 }

    public func intersects(_ other: MapRect) -> Bool {
        minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
    }
}

/// One category pill to place, with the facts to draw around it.
public struct MapCategoryInput: Sendable, Equatable {
    public var id: String
    public var pillSize: MapSize
    /// The AI indexes (into the caller's color list) that know each fact, in fact order.
    public var facts: [MapFactInput]
    public init(id: String, pillSize: MapSize, facts: [MapFactInput]) { self.id = id; self.pillSize = pillSize; self.facts = facts }
}

public struct MapFactInput: Sendable, Equatable {
    public var id: String
    public var aiCount: Int
    public init(id: String, aiCount: Int) { self.id = id; self.aiCount = aiCount }
}

public struct MapPill: Sendable, Equatable {
    public var id: String
    public var rect: MapRect
    public var angle: Double   // degrees
}

public struct MapDot: Sendable, Equatable {
    public var offset: MapPoint
    public var radius: Double
}

public struct MapCluster: Sendable, Equatable {
    public var factId: String
    public var categoryId: String
    public var point: MapPoint
    public var dots: [MapDot]
}

public struct MapLayout: Sendable, Equatable {
    public var pills: [MapPill]
    public var clusters: [MapCluster]
}

/// Pure math for the map hero, in design units (390 × 350), scaled by the view.
public enum MapGeometry {
    public static let width = 390.0
    public static let height = 350.0
    public static let center = MapPoint(x: 195, y: 175)
    public static let youDiameter = 56.0
    public static let pillRadiusX = 118.0
    public static let pillRadiusY = 100.0
    public static let factRadius = 150.0
    public static let factRadiusOuter = 172.0
    public static let maxDotsPerCategory = 16
    public static let margin = 6.0
    public static let clusterBox = 10.0
    public static let ringRadii: [Double] = [62, 100, 150, 205]
    public static let ringPhases: [Double] = [0, 1.2, 2.4, 3.6]
    public static let ringOpacities: [Double] = [0.34, 0.30, 0.26, 0.20]
    public static let ringDelays: [Double] = [0, 1.5, 3, 4.5]

    public static var youRect: MapRect { MapRect(center: center, size: MapSize(width: youDiameter, height: youDiameter)) }

    private static func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }

    /// Angle of pill i of n: −90° + i·360°/n.
    public static func pillAngle(_ i: Int, of n: Int) -> Double { -90 + Double(i) * 360 / Double(n) }

    /// Places the pills on an ellipse, pushes overlapping pairs apart, clamps them inside the hero,
    /// then places each category's facts on the fact ring and moves clusters off pills.
    public static func layout(_ categories: [MapCategoryInput]) -> MapLayout {
        let n = categories.count
        guard n > 0 else { return MapLayout(pills: [], clusters: []) }
        var pills: [MapPill] = categories.enumerated().map { i, c in
            let a = pillAngle(i, of: n)
            return MapPill(id: c.id, rect: MapRect(center: MapPoint(x: center.x + pillRadiusX * cos(rad(a)),
                                                                     y: center.y + pillRadiusY * sin(rad(a))),
                                                   size: c.pillSize), angle: a)
        }
        resolveOverlaps(&pills)

        var clusters: [MapCluster] = []
        let sector = 360.0 / Double(n)
        for (i, category) in categories.enumerated() {
            let a = pills[i].angle
            let facts = Array(category.facts.prefix(maxDotsPerCategory))
            let k = facts.count
            for (m, fact) in facts.enumerated() {
                let angle: Double = k == 1 ? a - 0.42 * sector : a + 0.42 * sector * (2 * Double(m) / Double(k - 1) - 1)
                let r = (k > 10 && m % 2 == 1) ? factRadiusOuter : factRadius
                var radius = r
                var point = MapPoint(x: center.x + radius * cos(rad(angle)), y: center.y + radius * sin(rad(angle)))
                var steps = 0
                while steps < 3 && pills.contains(where: { $0.rect.intersects(box(point)) }) {
                    radius += 8
                    point = MapPoint(x: center.x + radius * cos(rad(angle)), y: center.y + radius * sin(rad(angle)))
                    steps += 1
                }
                point = clampCluster(point)
                if hitsPill(point, pills) {
                    // Clamping can push a cluster back onto a pill at the hero's edge: look nearby for a free spot,
                    // nearest angle first, then other radii. When none is free (a full map at the largest text sizes,
                    // Dec 12), look further.
                    let near: [(angles: [Double], radii: [Double])] = [
                        ([0, 6, -6, 12, -12, 18, -18, 24, -24], [0, -8, -16, 8, 16, -24]),
                        ([30, -30, 36, -36, 42, -42, 48, -48], [0, -8, -16, -24, -32, 8, 16, 24]),
                    ]
                    search: for (angles, radii) in near {
                        for dAngle in angles {
                            for dr in radii {
                                let candidate = clampCluster(MapPoint(x: center.x + (r + dr) * cos(rad(angle + dAngle)),
                                                                      y: center.y + (r + dr) * sin(rad(angle + dAngle))))
                                if !hitsPill(candidate, pills) && !youRect.intersects(box(candidate)) {
                                    point = candidate
                                    break search
                                }
                            }
                        }
                    }
                }
                clusters.append(MapCluster(factId: fact.id, categoryId: category.id, point: point, dots: dots(count: fact.aiCount)))
            }
        }
        return MapLayout(pills: pills, clusters: clusters)
    }

    static func clampCluster(_ p: MapPoint) -> MapPoint {
        MapPoint(x: min(max(p.x, clusterBox), width - clusterBox), y: min(max(p.y, clusterBox), height - clusterBox))
    }

    static func hitsPill(_ p: MapPoint, _ pills: [MapPill]) -> Bool {
        pills.contains { $0.rect.intersects(box(p)) }
    }

    static func box(_ p: MapPoint) -> MapRect {
        MapRect(center: p, size: MapSize(width: clusterBox * 2, height: clusterBox * 2))
    }

    /// Pushes overlapping pairs apart horizontally by half the overlap plus 4 pt each, keeps pills off the
    /// You node, and clamps every pill inside the hero with a 6 pt margin.
    static func resolveOverlaps(_ pills: inout [MapPill]) {
        for _ in 0..<12 {
            var moved = false
            for i in pills.indices {
                for j in pills.indices where j > i && pills[i].rect.intersects(pills[j].rect) {
                    let overlap = min(pills[i].rect.maxX, pills[j].rect.maxX) - max(pills[i].rect.minX, pills[j].rect.minX)
                    let push = overlap / 2 + 4
                    let iIsLeft = pills[i].rect.center.x < pills[j].rect.center.x
                        || (pills[i].rect.center.x == pills[j].rect.center.x && i < j)
                    pills[i].rect.center.x += iIsLeft ? -push : push
                    pills[j].rect.center.x += iIsLeft ? push : -push
                    moved = true
                }
            }
            if moveOffYou(&pills) { moved = true }
            for i in pills.indices { clamp(&pills[i]) }
            if !moved { break }
        }
        // Two pills one above the other at a side can't be pushed apart sideways once one reaches the edge: wide pills
        // at the largest text sizes, such as Sensitive Info over Goals (Dec 12). What still overlaps is pushed apart up
        // and down. A layout the sideways pass settles stays as it was.
        guard pills.indices.contains(where: { i in pills.indices.contains { j in j > i && pills[i].rect.intersects(pills[j].rect) } })
        else { return }
        for _ in 0..<12 {
            var moved = false
            for i in pills.indices {
                for j in pills.indices where j > i && pills[i].rect.intersects(pills[j].rect) {
                    let overlap = min(pills[i].rect.maxY, pills[j].rect.maxY) - max(pills[i].rect.minY, pills[j].rect.minY)
                    let push = overlap / 2 + 4
                    let iIsAbove = pills[i].rect.center.y < pills[j].rect.center.y
                        || (pills[i].rect.center.y == pills[j].rect.center.y && i < j)
                    pills[i].rect.center.y += iIsAbove ? -push : push
                    pills[j].rect.center.y += iIsAbove ? push : -push
                    moved = true
                }
            }
            if moveOffYou(&pills) { moved = true }
            for i in pills.indices { clamp(&pills[i]) }
            if !moved { break }
        }
    }

    /// Moves any pill on the You node straight away from it, vertically (there's more room above and below).
    static func moveOffYou(_ pills: inout [MapPill]) -> Bool {
        var moved = false
        for i in pills.indices where pills[i].rect.intersects(youRect) {
            let you = youRect
            if pills[i].rect.center.y < center.y {
                pills[i].rect.center.y = you.minY - pills[i].rect.size.height / 2 - 4
            } else {
                pills[i].rect.center.y = you.maxY + pills[i].rect.size.height / 2 + 4
            }
            moved = true
        }
        return moved
    }

    static func clamp(_ pill: inout MapPill) {
        let w = pill.rect.size.width, h = pill.rect.size.height
        pill.rect.center.x = min(max(pill.rect.center.x, margin + w / 2), max(margin + w / 2, width - margin - w / 2))
        pill.rect.center.y = min(max(pill.rect.center.y, margin + h / 2), max(margin + h / 2, height - margin - h / 2))
    }

    /// Dot offsets and radii within one fact's cluster. From four AIs up each dot is placed on a ring
    /// inside the cluster's box. The gap may shrink with very large numbers of custom AIs.
    public static func dots(count n: Int) -> [MapDot] {
        switch n {
        case ...1: return [MapDot(offset: MapPoint(x: 0, y: 0), radius: 5.5)]
        case 2: return [MapDot(offset: MapPoint(x: -5.5, y: 0), radius: 4.5), MapDot(offset: MapPoint(x: 5.5, y: 0), radius: 4.5)]
        case 3: return [MapDot(offset: MapPoint(x: 0, y: -5.5), radius: 4.5), MapDot(offset: MapPoint(x: -5.5, y: 4), radius: 4.5),
                        MapDot(offset: MapPoint(x: 5.5, y: 4), radius: 4.5)]
        default:
            // Neighbours on a ring of radius d are d·s apart, centre to centre, with s = 2·sin(π/n). The largest
            // radius (up to 4) that leaves a 0.4 gap and keeps d + radius inside the box.
            let s = 2 * sin(.pi / Double(n))
            let gap = min(0.4, clusterBox * s / 4)
            let radius = min(4, (clusterBox - gap / s) / (2 / s + 1))
            let ring = max(6, (2 * radius + gap) / s)
            return (0..<n).map { k in
                let a = -Double.pi / 2 + 2 * .pi * Double(k) / Double(n)
                return MapDot(offset: MapPoint(x: ring * cos(a), y: ring * sin(a)), radius: radius)
            }
        }
    }

    /// Picks a bounded sample of facts so the map represents each AI approximately in proportion to its
    /// contributions. Smaller contributors get a turn first when their represented fraction is lower.
    /// With more disjoint contributors than available slots, some will necessarily be absent.
    public static func drawnFacts(_ aiKeys: [[String]], limit: Int = maxDotsPerCategory) -> [Int] {
        guard limit > 0 else { return [] }
        guard aiKeys.count > limit else { return Array(aiKeys.indices) }
        let keys = aiKeys.map { list -> [String] in
            guard !list.isEmpty else { return ["other"] }
            var seen = Set<String>()
            return list.filter { seen.insert($0).inserted }
        }
        // Index candidates once. Within an AI's queue, prefer facts with fewer co-reporters,
        // then the earlier fact. This preserves the selection rule without rescanning all facts per AI and slot.
        var order: [String] = []
        var candidates: [String: [Int]] = [:]
        for (index, list) in keys.enumerated() {
            for key in list {
                if candidates[key] == nil { order.append(key) }
                candidates[key, default: []].append(index)
            }
        }
        for key in order {
            candidates[key]!.sort { keys[$0].count != keys[$1].count ? keys[$0].count < keys[$1].count : $0 < $1 }
        }
        var cursor: [String: Int] = [:]
        var shown: [String: Int] = [:]
        var chosen = Set<Int>()
        while chosen.count < limit {
            var next: (index: Int, fraction: Double, total: Int)?
            for key in order {
                guard let indices = candidates[key] else { continue }
                var i = cursor[key, default: 0]
                while i < indices.count && chosen.contains(indices[i]) { i += 1 }
                cursor[key] = i
                guard i < indices.count else { continue }
                let fraction = Double(shown[key, default: 0]) / Double(indices.count)
                if let next, next.fraction < fraction || (next.fraction == fraction && next.total >= indices.count) {
                    continue
                }
                next = (indices[i], fraction, indices.count)
            }
            guard let next else { break }
            chosen.insert(next.index)
            for key in keys[next.index] { shown[key, default: 0] += 1 }
        }
        return chosen.sorted()
    }

    // MARK: Decoration

    /// 12 spokes at −90° + 30°·k from r 34 to r 215.
    public static func spokes() -> [(MapPoint, MapPoint)] {
        (0..<12).map { k in
            let a = rad(-90 + 30 * Double(k))
            return (MapPoint(x: center.x + 34 * cos(a), y: center.y + 34 * sin(a)),
                    MapPoint(x: center.x + 215 * cos(a), y: center.y + 215 * sin(a)))
        }
    }

    /// A wavy ring: r(t) = R + 3.5·sin(12t + φ), 145 points.
    public static func ring(radius R: Double, phase φ: Double, scale: Double = 1) -> [MapPoint] {
        (0..<145).map { k in
            let t = 2 * .pi * Double(k) / 144
            let r = (R + 3.5 * sin(12 * t + φ)) * scale
            return MapPoint(x: center.x + r * cos(t), y: center.y + r * sin(t))
        }
    }

    /// Line i (0…9) across: y = 15 + 38i + 6·sin(2πx/120 + 0.7i), x from −120 to 510 in steps of 10.
    public static func netAcross(_ i: Int, density: Int = 1, from: Double = -120, through: Double = 510) -> [MapPoint] {
        let step = 10.0 / Double(density)
        return stride(from: from, through: through, by: step).map { x in
            MapPoint(x: x, y: 15 + 38 * Double(i) + 6 * sin(2 * .pi * x / 120 + 0.7 * Double(i)))
        }
    }

    /// Line j (0…10) down: x = −120 + 60j + 6·sin(2πy/160), y from 0 to 350 in steps of 10.
    public static func netDown(_ j: Int, density: Int = 1) -> [MapPoint] {
        let step = 10.0 / Double(density)
        return stride(from: 0.0, through: 350.0, by: step).map { y in
            MapPoint(x: -120 + 60 * Double(j) + 6 * sin(2 * .pi * y / 160), y: y)
        }
    }

    /// Net drift: translateX 0 → −120 over 18 s, looping.
    public static func netOffset(time t: Double) -> Double {
        let phase = t.truncatingRemainder(dividingBy: 18) / 18
        return -120 * phase
    }

    /// Web ripple: s(t) = 1 + 0.015·(1 − cos(2π(t − delay)/6)); 1 before the ring's delay has passed.
    public static func rippleScale(time t: Double, delay: Double) -> Double {
        guard t >= delay else { return 1 }
        return 1 + 0.015 * (1 - cos(2 * .pi * (t - delay) / 6))
    }
}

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
    /// Half the size of a cluster across, in design units: `clusterBox` unless the map had to make its dots smaller.
    public var box: Double = MapGeometry.clusterBox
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
    public static let margin = 6.0
    public static let clusterBox = 10.0
    /// Cluster half-sizes the map tries, largest first. A map too full for one size tries the next, so the dots get
    /// smaller only when they have to (Andrew, Dec 11: "keep what we have now for the map but fit more on the map").
    public static let clusterBoxes: [Double] = [10, 9, 8, 7, 6]
    /// Space between neighbouring clusters, in design units.
    public static let clusterGap = 2.0
    public static let ringRadii: [Double] = [62, 100, 150, 205]
    public static let ringPhases: [Double] = [0, 1.2, 2.4, 3.6]
    public static let ringOpacities: [Double] = [0.34, 0.30, 0.26, 0.20]
    public static let ringDelays: [Double] = [0, 1.5, 3, 4.5]

    public static var youRect: MapRect { MapRect(center: center, size: MapSize(width: youDiameter, height: youDiameter)) }

    private static func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }

    /// Angle of pill i of n: −90° + i·360°/n.
    public static func pillAngle(_ i: Int, of n: Int) -> Double { -90 + Double(i) * 360 / Double(n) }

    /// Places the pills on an ellipse, pushes overlapping pairs apart and clamps them inside the hero. Then places each
    /// topic's facts, most important first (the order given): a fact takes its usual place on the fact ring if that is
    /// free, or else the nearest free place outside the ring of pills, so a big topic spreads into the outer band and
    /// the corners instead of stopping at a fixed number of dots. Clusters never touch each other, a pill or the edge.
    /// If the facts don't all fit, the clusters get smaller (`clusterBoxes`); at the smallest size the topics take
    /// turns until the map is full, so what's left out is the last facts of the biggest topics.
    /// `stretch` is how much taller the map is drawn than its usual shape (MapHero's sy / sx): in design units a
    /// cluster is then `box / stretch` tall, so clusters can sit closer together vertically.
    public static func layout(_ categories: [MapCategoryInput], stretch: Double = 1) -> MapLayout {
        let n = categories.count
        guard n > 0 else { return MapLayout(pills: [], clusters: []) }
        var pills: [MapPill] = categories.enumerated().map { i, c in
            let a = pillAngle(i, of: n)
            return MapPill(id: c.id, rect: MapRect(center: MapPoint(x: center.x + pillRadiusX * cos(rad(a)),
                                                                     y: center.y + pillRadiusY * sin(rad(a))),
                                                   size: c.pillSize), angle: a)
        }
        resolveOverlaps(&pills)
        let total = categories.reduce(0) { $0 + $1.facts.count }
        let stretch = max(1, stretch)
        var best = MapLayout(pills: pills, clusters: [], box: clusterBox)
        // At the usual size a fact may sit just beside its usual place, so a map that fits looks as it always has; a
        // fuller map packs clusters on the grid only, which holds the most.
        let tries = [(clusterBoxes[0], true)] + clusterBoxes.map { ($0, false) }
        for (box, nudge) in tries {
            let clusters = place(categories, pills: pills, box: box, stretch: stretch, nudge: nudge)
            if clusters.count == total { return MapLayout(pills: pills, clusters: clusters, box: box) }
            if clusters.count > best.clusters.count { best = MapLayout(pills: pills, clusters: clusters, box: box) }
        }
        return best
    }

    /// A fact's usual place: k facts spread over 84% of the topic's sector on the fact ring, every other one on the
    /// outer ring past 10 facts.
    static func ringPoint(angle a: Double, sector: Double, m: Int, k: Int) -> MapPoint {
        let angle: Double = k == 1 ? a - 0.42 * sector : a + 0.42 * sector * (2 * Double(m) / Double(k - 1) - 1)
        let r = (k > 10 && m % 2 == 1) ? factRadiusOuter : factRadius
        return MapPoint(x: center.x + r * cos(rad(angle)), y: center.y + r * sin(rad(angle)))
    }

    /// Distance as drawn: vertical design units are `stretch` times taller on screen.
    static func drawnDistance(_ a: MapPoint, _ b: MapPoint, stretch: Double) -> Double {
        let dx = a.x - b.x, dy = (a.y - b.y) * stretch
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Whether a cluster of half-size `box` at `p` is inside the hero (a gap in from the edge), outside the ring of
    /// pills and off every pill.
    static func canHold(_ p: MapPoint, pills: [MapPill], box: Double, stretch: Double) -> Bool {
        let w = box + clusterGap, h = (box + clusterGap) / stretch
        guard p.x >= w - 0.001, p.x <= width - w + 0.001, p.y >= h - 0.001, p.y <= height - h + 0.001 else { return false }
        let ex = (p.x - center.x) / pillRadiusX, ey = (p.y - center.y) / pillRadiusY
        guard ex * ex + ey * ey >= 1 else { return false }
        let cluster = MapRect(center: p, size: MapSize(width: 2 * box + clusterGap, height: 2 * h + clusterGap / stretch))
        return !pills.contains { $0.rect.intersects(cluster) } && !youRect.intersects(cluster)
    }

    /// Every place a cluster could go: a honeycomb grid whose neighbours are one cluster plus a gap apart as drawn.
    static func spots(pills: [MapPill], box: Double, stretch: Double) -> [MapPoint] {
        let step = 2 * box + clusterGap, rowStep = step * 0.8660254 / stretch
        var out: [MapPoint] = []
        var row = 0
        let inset = box + clusterGap
        var y = inset / stretch
        while y <= height - inset / stretch + 0.001 {
            var x = inset + (row % 2 == 1 ? step / 2 : 0)
            while x <= width - inset + 0.001 {
                let p = MapPoint(x: x, y: y)
                if canHold(p, pills: pills, box: box, stretch: stretch) { out.append(p) }
                x += step
            }
            y += rowStep
            row += 1
        }
        return out
    }

    /// Places as many facts as fit with clusters of half-size `box`, topics taking turns one fact at a time. The
    /// first fact with nowhere to go means the map is full, and placing stops there.
    static func place(_ categories: [MapCategoryInput], pills: [MapPill], box: Double, stretch: Double, nudge: Bool) -> [MapCluster] {
        let sector = 360.0 / Double(categories.count)
        let apart = 2 * box + clusterGap
        let free = spots(pills: pills, box: box, stretch: stretch)
        var blocked = [Bool](repeating: false, count: free.count)
        var placed: [MapPoint] = []
        var result: [(i: Int, m: Int, cluster: MapCluster)] = []
        let longest = categories.map(\.facts.count).max() ?? 0
        full: for m in 0..<longest {
            for (i, category) in categories.enumerated() where m < category.facts.count {
                let k = category.facts.count
                let target = ringPoint(angle: pills[i].angle, sector: sector, m: m, k: k)
                func isOpen(_ p: MapPoint) -> Bool {
                    canHold(p, pills: pills, box: box, stretch: stretch)
                        && placed.allSatisfy { drawnDistance($0, p, stretch: stretch) >= apart - 0.001 }
                }
                // Its usual place, or one just beside it on or near the ring, as the map has always nudged clusters
                // off pills; then the nearest free place on the grid.
                var point: MapPoint?
                let rings: [Double] = nudge ? [0, 8, -8, 16] : [0]
                let turns: [Double] = nudge ? [0, 4, -4, 8, -8] : [0]
                let usualRadius = (k > 10 && m % 2 == 1) ? factRadiusOuter : factRadius
                let usualAngle = atan2(target.y - center.y, target.x - center.x) * 180 / .pi
                nudging: for dr in rings {
                    for dAngle in turns {
                        let r = usualRadius + dr, a = rad(usualAngle + dAngle)
                        let candidate = MapPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
                        if isOpen(candidate) { point = candidate; break nudging }
                    }
                }
                if point == nil {
                    var nearest = -1, nearestDistance = Double.infinity
                    for j in free.indices where !blocked[j] {
                        let d = drawnDistance(free[j], target, stretch: stretch)
                        if d < nearestDistance { nearestDistance = d; nearest = j }
                    }
                    if nearest >= 0 { point = free[nearest] }
                }
                guard let point else { break full }
                placed.append(point)
                for j in free.indices where !blocked[j] && drawnDistance(free[j], point, stretch: stretch) < apart - 0.001 {
                    blocked[j] = true
                }
                let fact = category.facts[m]
                result.append((i, m, MapCluster(factId: fact.id, categoryId: category.id, point: point,
                                                dots: dots(count: fact.aiCount, box: box))))
            }
        }
        return result.sorted { ($0.i, $0.m) < ($1.i, $1.m) }.map(\.cluster)
    }

    /// A cluster's box at the usual size, as drawn on the map's usual shape.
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
            for i in pills.indices where pills[i].rect.intersects(youRect) {
                // Move straight away from the You node, vertically (there's more room above and below).
                let you = youRect
                if pills[i].rect.center.y < center.y {
                    pills[i].rect.center.y = you.minY - pills[i].rect.size.height / 2 - 4
                } else {
                    pills[i].rect.center.y = you.maxY + pills[i].rect.size.height / 2 + 4
                }
                moved = true
            }
            for i in pills.indices { clamp(&pills[i]) }
            if !moved { break }
        }
    }

    static func clamp(_ pill: inout MapPill) {
        let w = pill.rect.size.width, h = pill.rect.size.height
        pill.rect.center.x = min(max(pill.rect.center.x, margin + w / 2), max(margin + w / 2, width - margin - w / 2))
        pill.rect.center.y = min(max(pill.rect.center.y, margin + h / 2), max(margin + h / 2, height - margin - h / 2))
    }

    /// Dot offsets and radii for a fact known by n AIs, in a cluster of half-size `box`. Dots never overlap, so no
    /// AI's color covers another's: from 5 AIs up they get smaller, so the ring stays inside the cluster's box with a
    /// small gap between neighbours. A smaller box scales everything down. Custom AI names mean a fact can have any
    /// number of AIs: past about 150 the 0.4 gap alone was wider than the box allows and the radius went below zero
    /// (Codex review, Dec 11), so the gap shrinks with the ring and the dots stay above zero.
    public static func dots(count n: Int, box: Double = clusterBox) -> [MapDot] {
        let f = box / clusterBox
        func dot(_ x: Double, _ y: Double, _ r: Double) -> MapDot { MapDot(offset: MapPoint(x: x * f, y: y * f), radius: r * f) }
        switch n {
        case ...1: return [dot(0, 0, 5.5)]
        case 2: return [dot(-5.5, 0, 4.5), dot(5.5, 0, 4.5)]
        // An even triangle 0.4 apart: the old one (0, −5.5), (±5.5, 4) reached 11.3 from the middle, past its box.
        case 3: return [dot(0, -5.427, 4.5), dot(-4.7, 2.7135, 4.5), dot(4.7, 2.7135, 4.5)]
        default:
            // Neighbours on a ring of radius d are d·s apart, centre to centre, with s = 2·sin(π/n). The largest
            // radius (up to 4) that leaves a 0.4 gap and keeps d + radius inside the box.
            let s = 2 * sin(.pi / Double(n)), gap = min(0.4 * f, box * s / 4)
            let radius = min(4 * f, (box - gap / s) / (2 / s + 1))
            let ring = max(6 * f, (2 * radius + gap) / s)
            return (0..<n).map { k in
                let a = -Double.pi / 2 + 2 * .pi * Double(k) / Double(n)
                return MapDot(offset: MapPoint(x: ring * cos(a), y: ring * sin(a)), radius: radius)
            }
        }
    }

    /// A topic's facts, most important to draw first. `aiKeys` holds the AIs that know each fact, in the topic's
    /// order. Facts used to be drawn in order, so the AI added first filled the topic and an AI that knows more could
    /// show less (Andrew, Dec 11). Now each step goes to the AI with the smallest share of its facts placed so far (on
    /// a tie, the one that knows more), and takes its fact that adds the fewest dots for other AIs, then the earliest.
    /// So however many the map has room for, each AI's share of the dots follows its share of the topic's facts, and
    /// every AI that knows anything there is in the first few.
    public static func fairOrder(_ aiKeys: [[String]]) -> [Int] {
        // An AI counts once per fact, however often it's listed (Codex review, Dec 11).
        let keys = aiKeys.map { list -> [String] in
            guard !list.isEmpty else { return ["other"] }
            var seen = Set<String>()
            return list.filter { seen.insert($0).inserted }
        }
        var order: [String] = []
        var total: [String: Int] = [:]
        for list in keys {
            for key in list {
                if total[key] == nil { order.append(key) }
                total[key, default: 0] += 1
            }
        }
        var queue: [String: [Int]] = [:]
        for key in order {
            queue[key] = keys.indices.filter { keys[$0].contains(key) }
                .sorted { keys[$0].count != keys[$1].count ? keys[$0].count < keys[$1].count : $0 < $1 }
        }
        var head: [String: Int] = [:]
        var shown: [String: Int] = [:]
        var chosen = [Bool](repeating: false, count: keys.count)
        var out: [Int] = []
        while out.count < keys.count {
            let open = order.filter { key in
                let q = queue[key]!
                var h = head[key, default: 0]
                while h < q.count && chosen[q[h]] { h += 1 }
                head[key] = h
                return h < q.count
            }
            guard let next = open.min(by: { a, b in
                let ra = Double(shown[a, default: 0]) / Double(total[a]!), rb = Double(shown[b, default: 0]) / Double(total[b]!)
                return ra != rb ? ra < rb : total[a]! > total[b]!
            }) else { break }
            let pick = queue[next]![head[next]!]
            chosen[pick] = true
            out.append(pick)
            for key in keys[pick] { shown[key, default: 0] += 1 }
        }
        return out
    }

    /// Which of a topic's facts get drawn when only `limit` fit: the first `limit` of `fairOrder`, in their order.
    public static func drawnFacts(_ aiKeys: [[String]], limit: Int) -> [Int] {
        guard aiKeys.count > limit else { return Array(aiKeys.indices) }
        return Array(fairOrder(aiKeys).prefix(limit)).sorted()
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

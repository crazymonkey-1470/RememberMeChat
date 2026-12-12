import SwiftUI
import UIKit
import RMCCore

extension DynamicTypeSize {
    var uiCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

/// Measures pill sizes with the same fonts the pills use, so the geometry can avoid overlaps.
enum PillMetrics {
    static let maxTypeSize = DynamicTypeSize.xxLarge

    @MainActor
    static func size(title: String, count: String, typeSize: DynamicTypeSize) -> CGSize {
        let traits = UITraitCollection(preferredContentSizeCategory: min(typeSize, maxTypeSize).uiCategory)
        let metrics = UIFontMetrics(forTextStyle: .footnote)
        let medium = metrics.scaledFont(for: UIFont(name: Typo.interMedium, size: 13) ?? .systemFont(ofSize: 13, weight: .medium), compatibleWith: traits)
        let regular = metrics.scaledFont(for: UIFont(name: Typo.interRegular, size: 13) ?? .systemFont(ofSize: 13), compatibleWith: traits)
        let titleWidth = (title as NSString).size(withAttributes: [.font: medium]).width
        let countWidth = count.isEmpty ? 0 : (count as NSString).size(withAttributes: [.font: regular]).width + 6
        return CGSize(width: ceil(13 + titleWidth + countWidth + 13) + 2, height: max(44, ceil(medium.lineHeight) + 16))
    }
}

/// Everything the Canvas draws, precomputed so the drawing closure only reads plain values.
struct HeroScene: Sendable {
    struct Dot: Sendable { var center: CGPoint; var radius: CGFloat; var color: Color; var hollow: Bool; var opacity: Double }
    struct Thread: Sendable { var from: CGPoint; var to: CGPoint; var opacity: Double; var width: CGFloat = 0.8 }
    var dots: [Dot] = []
    var threads: [Thread] = []
    var pillBoxes: [CGRect] = []
    var clusterBoxes: [CGRect] = []
    var netAcross: [Path] = []
    var netDown: [Path] = []
    var showWeb = true
    var debugBoxes = false
}

/// The wave-net mind map: net, web, threads and dots in one Canvas; pills and the You node as real views.
struct MapHero: View {
    var groups: [MapGroup]
    var vault: Vault
    var filter: String?
    var selectedGroupId: String?
    var firstRun: Bool = false
    var animate: Bool
    var debugBoxes: Bool = false
    /// A fixed height. Taller than the usual 390×350 shape spreads the map out vertically, up to `maxStretch` times
    /// (the Map tab, Dec 10: "bigger, more full, easier to see the connections"). Nil keeps the usual shape.
    var height: CGFloat? = nil
    var onSelect: (String) -> Void = { _ in }

    /// How much taller than its usual shape the map may be drawn.
    static let maxStretch: CGFloat = 1.45

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var animating: Bool { animate && !reduceMotion && scenePhase == .active }

    var body: some View {
        // The design area keeps the 390×350 ratio and fits the space it's given; the frame is full width so the
        // net and web reach both edges of the screen. On first run there are no pills, only You on the net, so the
        // frame is shorter (a band through the middle of the design area) and all three first-run buttons fit above
        // the floating tab bar without scrolling. With a height, the map stretches vertically to fill it.
        if let height {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .overlay { GeometryReader { geo in content(size: geo.size) } }
                .clipped()
        } else {
            Color.clear
                .aspectRatio(MapGeometry.width / (firstRun ? Self.firstRunHeight : MapGeometry.height), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay { GeometryReader { geo in content(size: geo.size) } }
                .clipped()
        }
    }

    /// Design units of height shown on first run; the band is centred on You and keeps the full-width scale.
    static let firstRunHeight: Double = 240

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        // First run fills the width and crops top and bottom; otherwise the whole design area fits, and a taller
        // frame stretches it vertically (`sy` up to `maxStretch` times `sx`). Pills, dots and You keep their shape.
        let sx = firstRun ? size.width / MapGeometry.width
                          : min(size.width / MapGeometry.width, size.height / MapGeometry.height)
        let sy = firstRun ? sx : min(max(sx, size.height / MapGeometry.height), sx * Self.maxStretch)
        let origin = CGPoint(x: (size.width - MapGeometry.width * sx) / 2, y: (size.height - MapGeometry.height * sy) / 2)
        let pillSizes = groups.map { PillMetrics.size(title: $0.title, count: "\($0.facts.count)", typeSize: typeSize) }
        // How much taller than its usual shape the map is drawn: clusters can sit closer in design units vertically.
        let stretch = Double(sy / sx)
        let layout = MapGeometry.layout(zip(groups, pillSizes).map { group, size in
            // Most important first, so if the map fills up, each AI's share of a topic's dots still matches what it
            // knows there.
            let ordered = MapGeometry.fairOrder(group.facts.map { vault.aiKeys(of: $0) }).map { group.facts[$0] }
            return MapCategoryInput(id: group.id,
                                    pillSize: MapSize(width: Double(size.width / sx), height: Double(size.height / sy)),
                                    facts: ordered.map { MapFactInput(id: $0.id, aiCount: max(1, $0.aiKeys.count)) })
        }, stretch: stretch)
        let scene = makeScene(layout: layout, stretch: stretch, left: -origin.x / sx, right: (size.width - origin.x) / sx)
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { timeline in
                let t = animating ? timeline.date.timeIntervalSinceReferenceDate : 0
                Canvas { context, _ in
                    HeroDrawing.draw(scene, time: t, sx: sx, sy: sy, origin: origin, in: &context)
                }
            }
            .accessibilityHidden(true)

            YouNode(diameter: MapGeometry.youDiameter * sx)
                .position(x: origin.x + MapGeometry.center.x * sx, y: origin.y + MapGeometry.center.y * sy)
                .accessibilityHidden(true)

            if !firstRun {
                ForEach(Array(layout.pills.enumerated()), id: \.element.id) { index, pill in
                    let group = groups[index]
                    PillView(title: group.title, count: group.facts.count,
                             selected: group.id == selectedGroupId,
                             dimmed: filter.map { ai in !group.facts.contains { $0.isReported(by: ai) } } ?? false) {
                        onSelect(group.id)
                    }
                    .dynamicTypeSize(...PillMetrics.maxTypeSize)
                    .frame(width: pillSizes[index].width, height: pillSizes[index].height)
                    .position(x: origin.x + pill.rect.center.x * sx, y: origin.y + pill.rect.center.y * sy)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// `left` and `right` are the visible edges in design units; the net covers them even while it drifts 120 units left.
    private func makeScene(layout: MapLayout, stretch: Double, left: Double, right: Double) -> HeroScene {
        var scene = HeroScene()
        let from = min(-120, left - 130), through = max(510, right + 10)
        scene.netAcross = (0..<10).map { HeroDrawing.path(MapGeometry.netAcross($0, from: from, through: through)) }
        let firstColumn = Int(floor((from + 120) / 60)) - 1, lastColumn = Int(ceil((through + 120) / 60)) + 1
        scene.netDown = (firstColumn...lastColumn).map { HeroDrawing.path(MapGeometry.netDown($0)) }
        scene.showWeb = !firstRun
        scene.debugBoxes = debugBoxes
        guard !firstRun else { return scene }
        let factsById = Dictionary(uniqueKeysWithValues: groups.flatMap(\.facts).map { ($0.id, $0) })
        let pillCenters = Dictionary(uniqueKeysWithValues: layout.pills.map { ($0.id, CGPoint(x: $0.rect.center.x, y: $0.rect.center.y)) })
        for pill in layout.pills {
            scene.pillBoxes.append(CGRect(x: pill.rect.minX, y: pill.rect.minY, width: pill.rect.size.width, height: pill.rect.size.height))
        }
        // The picked topic's threads are brighter and drawn last, the others quieter, so its connections stand out.
        // A full map has many threads, so each is fainter.
        var picked: [HeroScene.Thread] = []
        let fade = min(1, max(0.45, (40 / Double(max(1, layout.clusters.count))).squareRoot()))
        for cluster in layout.clusters {
            guard let fact = factsById[cluster.factId] else { continue }
            let point = CGPoint(x: cluster.point.x, y: cluster.point.y)
            let known = filter.map { fact.isReported(by: $0) } ?? true
            if let from = pillCenters[cluster.categoryId] {
                let base = (known ? 0.55 : 0.12) * fade
                if selectedGroupId == nil {
                    scene.threads.append(.init(from: from, to: point, opacity: base))
                } else if cluster.categoryId == selectedGroupId {
                    picked.append(.init(from: from, to: point, opacity: known ? 0.9 : 0.2, width: 1.3))
                } else {
                    scene.threads.append(.init(from: from, to: point, opacity: base * 0.6))
                }
            }
            let state = vault.displayState(of: fact)
            let keys = vault.aiKeys(of: fact)
            let drawKeys = keys.isEmpty ? ["other"] : keys
            for (i, dot) in cluster.dots.enumerated() where i < drawKeys.count {
                let key = drawKeys[i]
                // Offsets are in drawn units, so a cluster stays round on a stretched map.
                scene.dots.append(.init(center: CGPoint(x: point.x + dot.offset.x, y: point.y + dot.offset.y / stretch),
                                        radius: dot.radius, color: Tok.ai(key), hollow: state == .guessed,
                                        opacity: filter == nil || filter == key ? 1 : 0.15))
            }
            scene.clusterBoxes.append(CGRect(x: point.x - layout.box, y: point.y - layout.box / stretch,
                                             width: layout.box * 2, height: layout.box * 2 / stretch))
        }
        scene.threads += picked
        return scene
    }
}

enum HeroDrawing {
    static func path(_ points: [MapPoint]) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: CGPoint(x: first.x, y: first.y))
        for point in points.dropFirst() { p.addLine(to: CGPoint(x: point.x, y: point.y)) }
        return p
    }

    /// Draws the scene with `sx` design units across and `sy` down per point. Points and paths are moved into
    /// screen space before drawing, so lines keep one width and dots stay round when the map is stretched.
    static func draw(_ scene: HeroScene, time t: Double, sx: CGFloat, sy: CGFloat, origin: CGPoint = .zero,
                     in context: inout GraphicsContext) {
        let screen = CGAffineTransform(a: sx, b: 0, c: 0, d: sy, tx: origin.x, ty: origin.y)
        func point(_ p: CGPoint) -> CGPoint { p.applying(screen) }
        // A design unit of line width, as when the map was only scaled evenly.
        let unit = sx

        // Net, drifting left and looping every 120 units.
        let drift = CGAffineTransform(translationX: MapGeometry.netOffset(time: t), y: 0).concatenating(screen)
        for line in scene.netAcross { context.stroke(line.applying(drift), with: .color(Tok.net.opacity(0.16)), lineWidth: unit) }
        for line in scene.netDown { context.stroke(line.applying(drift), with: .color(Tok.net.opacity(0.11)), lineWidth: unit) }

        if scene.showWeb {
            for (a, b) in MapGeometry.spokes() {
                var p = Path()
                p.move(to: point(CGPoint(x: a.x, y: a.y)))
                p.addLine(to: point(CGPoint(x: b.x, y: b.y)))
                context.stroke(p, with: .color(Tok.web.opacity(0.22)), lineWidth: unit)
            }
            let c = CGPoint(x: MapGeometry.center.x, y: MapGeometry.center.y)
            for k in 0..<4 {
                let s = MapGeometry.rippleScale(time: t, delay: MapGeometry.ringDelays[k])
                let ripple = CGAffineTransform(translationX: -c.x, y: -c.y)
                    .concatenating(CGAffineTransform(scaleX: s, y: s))
                    .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
                    .concatenating(screen)
                let ring = path(MapGeometry.ring(radius: MapGeometry.ringRadii[k], phase: MapGeometry.ringPhases[k]))
                context.stroke(ring.applying(ripple), with: .color(Tok.web.opacity(MapGeometry.ringOpacities[k])), lineWidth: unit)
            }
        }

        for thread in scene.threads {
            var p = Path()
            p.move(to: point(thread.from))
            p.addLine(to: point(thread.to))
            context.stroke(p, with: .color(Tok.thread.opacity(thread.opacity)), lineWidth: thread.width * unit)
        }

        for dot in scene.dots {
            let c = point(dot.center)
            let r = dot.radius * unit
            let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            if dot.hollow {
                // A guess is a ring with a faint fill of the same color, so an AI that guesses a lot still shows its
                // color in proportion to what it knows (an empty ring read as much less color, Dec 11).
                context.fill(circle, with: .color(Tok.ground.opacity(dot.opacity)))
                context.fill(circle, with: .color(dot.color.opacity(0.4 * dot.opacity)))
                // The ring is drawn inside the dot, so it never reaches a neighbouring dot (Codex review, Dec 11).
                let stroke = min(1.6 * unit, r * 0.65)
                let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2).insetBy(dx: stroke / 2, dy: stroke / 2))
                context.stroke(ring, with: .color(dot.color.opacity(dot.opacity)), lineWidth: stroke)
            } else {
                context.fill(circle, with: .color(dot.color.opacity(dot.opacity)))
            }
        }

        if scene.debugBoxes {
            for box in scene.pillBoxes { context.stroke(Path(box.applying(screen)), with: .color(.red), lineWidth: 0.5) }
            for box in scene.clusterBoxes { context.stroke(Path(box.applying(screen)), with: .color(.yellow), lineWidth: 0.5) }
        }
    }
}

struct YouNode: View {
    var diameter: CGFloat
    var body: some View {
        Circle()
            .fill(Tok.heading)
            .frame(width: diameter, height: diameter)
            // The word follows the text size until it fills the circle, then shrinks to fit. It was capped at Large,
            // which the accessibility audit reports as a font size the user can't change (Xcode 27.2).
            .overlay(Text("You").font(Typo.you).foregroundStyle(Tok.onHeading)
                .lineLimit(1).minimumScaleFactor(0.3).padding(diameter * 0.12))
    }
}

/// A category pill: height 44, fully rounded, padding 0 13, gap 6, count in muted 400.
struct PillView: View {
    var title: String
    var count: Int
    var selected: Bool
    var dimmed: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(Typo.chip).foregroundStyle(Tok.text)
                Text("\(count)").font(Typo.chipCount).foregroundStyle(Tok.muted)
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Capsule().fill(Tok.surface))
            .overlay(Capsule().stroke(selected ? Tok.text : Tok.pillBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(dimmed ? 0.35 : 1)
        .accessibilityLabel("\(title), \(count) \(count == 1 ? "fact" : "facts")")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("pill-\(title)")
    }
}

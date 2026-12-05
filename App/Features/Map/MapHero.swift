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
    struct Thread: Sendable { var from: CGPoint; var to: CGPoint; var opacity: Double }
    var dots: [Dot] = []
    var threads: [Thread] = []
    var pillBoxes: [CGRect] = []
    var clusterBoxes: [CGRect] = []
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
    var onSelect: (String) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var animating: Bool { animate && !reduceMotion && scenePhase == .active }

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / MapGeometry.width
            let pillSizes = groups.map { PillMetrics.size(title: $0.title, count: "\($0.facts.count)", typeSize: typeSize) }
            let layout = MapGeometry.layout(zip(groups, pillSizes).map { group, size in
                MapCategoryInput(id: group.id,
                                 pillSize: MapSize(width: Double(size.width / scale), height: Double(size.height / scale)),
                                 facts: group.facts.map { MapFactInput(id: $0.id, aiCount: max(1, $0.aiKeys.count)) })
            })
            let scene = makeScene(layout: layout)
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { timeline in
                    let t = animating ? timeline.date.timeIntervalSinceReferenceDate : 0
                    Canvas { context, _ in
                        HeroDrawing.draw(scene, time: t, scale: scale, in: &context)
                    }
                }
                .accessibilityHidden(true)

                YouNode(diameter: MapGeometry.youDiameter * scale)
                    .position(x: MapGeometry.center.x * scale, y: MapGeometry.center.y * scale)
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
                        .position(x: pill.rect.center.x * scale, y: pill.rect.center.y * scale)
                    }
                }
            }
        }
        .aspectRatio(MapGeometry.width / MapGeometry.height, contentMode: .fit)
        .clipped()
    }

    private func makeScene(layout: MapLayout) -> HeroScene {
        var scene = HeroScene()
        scene.showWeb = !firstRun
        scene.debugBoxes = debugBoxes
        guard !firstRun else { return scene }
        let factsById = Dictionary(uniqueKeysWithValues: groups.flatMap(\.facts).map { ($0.id, $0) })
        let pillCenters = Dictionary(uniqueKeysWithValues: layout.pills.map { ($0.id, CGPoint(x: $0.rect.center.x, y: $0.rect.center.y)) })
        for pill in layout.pills {
            scene.pillBoxes.append(CGRect(x: pill.rect.minX, y: pill.rect.minY, width: pill.rect.size.width, height: pill.rect.size.height))
        }
        for cluster in layout.clusters {
            guard let fact = factsById[cluster.factId] else { continue }
            let point = CGPoint(x: cluster.point.x, y: cluster.point.y)
            let known = filter.map { fact.isReported(by: $0) } ?? true
            if let from = pillCenters[cluster.categoryId] {
                scene.threads.append(.init(from: from, to: point, opacity: known ? 0.55 : 0.12))
            }
            let state = vault.displayState(of: fact)
            let keys = vault.aiKeys(of: fact)
            let drawKeys = keys.isEmpty ? ["other"] : keys
            for (i, dot) in cluster.dots.enumerated() where i < drawKeys.count {
                let key = drawKeys[i]
                scene.dots.append(.init(center: CGPoint(x: point.x + dot.offset.x, y: point.y + dot.offset.y),
                                        radius: dot.radius, color: Tok.ai(key), hollow: state == .guessed,
                                        opacity: filter == nil || filter == key ? 1 : 0.15))
            }
            scene.clusterBoxes.append(CGRect(x: point.x - MapGeometry.clusterBox, y: point.y - MapGeometry.clusterBox,
                                             width: MapGeometry.clusterBox * 2, height: MapGeometry.clusterBox * 2))
        }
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

    static func draw(_ scene: HeroScene, time t: Double, scale: CGFloat, in context: inout GraphicsContext) {
        context.scaleBy(x: scale, y: scale)

        // Net, drifting left and looping every 120 units.
        var net = context
        net.translateBy(x: MapGeometry.netOffset(time: t), y: 0)
        for i in 0..<10 { net.stroke(path(MapGeometry.netAcross(i)), with: .color(Tok.net.opacity(0.16)), lineWidth: 1) }
        for j in 0..<11 { net.stroke(path(MapGeometry.netDown(j)), with: .color(Tok.net.opacity(0.11)), lineWidth: 1) }

        if scene.showWeb {
            for (a, b) in MapGeometry.spokes() {
                var p = Path()
                p.move(to: CGPoint(x: a.x, y: a.y))
                p.addLine(to: CGPoint(x: b.x, y: b.y))
                context.stroke(p, with: .color(Tok.web.opacity(0.22)), lineWidth: 1)
            }
            for k in 0..<4 {
                var ring = context
                let s = MapGeometry.rippleScale(time: t, delay: MapGeometry.ringDelays[k])
                ring.translateBy(x: MapGeometry.center.x, y: MapGeometry.center.y)
                ring.scaleBy(x: s, y: s)
                ring.translateBy(x: -MapGeometry.center.x, y: -MapGeometry.center.y)
                ring.stroke(path(MapGeometry.ring(radius: MapGeometry.ringRadii[k], phase: MapGeometry.ringPhases[k])),
                            with: .color(Tok.web.opacity(MapGeometry.ringOpacities[k])), lineWidth: 1)
            }
        }

        for thread in scene.threads {
            var p = Path()
            p.move(to: thread.from)
            p.addLine(to: thread.to)
            context.stroke(p, with: .color(Tok.thread.opacity(thread.opacity)), lineWidth: 0.8)
        }

        for dot in scene.dots {
            let rect = CGRect(x: dot.center.x - dot.radius, y: dot.center.y - dot.radius, width: dot.radius * 2, height: dot.radius * 2)
            let circle = Path(ellipseIn: rect)
            if dot.hollow {
                context.fill(circle, with: .color(Tok.ground.opacity(dot.opacity)))
                context.stroke(circle, with: .color(dot.color.opacity(dot.opacity)), lineWidth: 1.6)
            } else {
                context.fill(circle, with: .color(dot.color.opacity(dot.opacity)))
            }
        }

        if scene.debugBoxes {
            for box in scene.pillBoxes { context.stroke(Path(box), with: .color(.red), lineWidth: 0.5) }
            for box in scene.clusterBoxes { context.stroke(Path(box), with: .color(.yellow), lineWidth: 0.5) }
        }
    }
}

struct YouNode: View {
    var diameter: CGFloat
    var body: some View {
        Circle()
            .fill(Tok.heading)
            .frame(width: diameter, height: diameter)
            .overlay(Text("You").font(Typo.you).foregroundStyle(Tok.onHeading).dynamicTypeSize(...DynamicTypeSize.large))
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

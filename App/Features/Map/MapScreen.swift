import SwiftUI
import RMCCore

struct MapScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.vault.visibleFacts.isEmpty && model.vault.imports.isEmpty {
                FirstRunView()
            } else {
                MapContent()
            }
        }
        .background(Tok.ground.ignoresSafeArea())
    }
}

struct FirstRunView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MapHero(groups: [], vault: model.vault, filter: nil, selectedGroupId: nil, firstRun: true,
                        animate: model.motionEnabled)
                    .padding(.horizontal, -20)
                H1("What do your AIs know about you?")
                    .accessibilityIdentifier("firstRunTitle")
                BodyText("Copy one prompt, paste it into ChatGPT, Claude or any AI, and see what it remembers about you, all in one map. Your data stays on this iPhone.")
                if let problem = model.loadProblem { MetaText(problem, color: Tok.danger) }
                Button("Add your first AI") { model.tab = .add }
                    .buttonStyle(.primary)
                    .padding(.top, 8)
                    .accessibilityIdentifier("addFirstAI")
                Button("Try a sample person") { model.loadSample() }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("trySample")
                // The less common ways out, quieter, so "Add your first AI" is clearly the next step.
                VStack(spacing: 0) {
                    restoreLink
                    privacyLink
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 32)
        }
    }

    private var restoreLink: some View {
        Button("Restore from a backup") { model.sheet = .data }
            .buttonStyle(.quietLink)
            .accessibilityIdentifier("restoreFromFirstRun")
    }

    /// Readable before anything is added (App Review guideline 5.1.1), not only from Your data.
    private var privacyLink: some View {
        Link("Privacy policy", destination: AppInfo.privacyPolicyURL)
            .buttonStyle(.quietLink)
            .accessibilityIdentifier("privacyPolicyFirstRun")
    }
}

struct MapContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The map as of a month on the time slider; nil is now, with every fact, dated or not.
    @State private var asOf: Month?

    var body: some View {
        let timeline = model.vault.learnedTimeline(now: Date())
        let shown = asOf.map { model.vault.factsKnown(asOf: $0) }
        let groups = model.vault.mapGroups(facts: shown)
        let selected = selectedGroup(in: groups)
        // The map comes first and gets the room (Andrew, Dec 10: "bigger, more full"); its numbers, the AI chips and
        // the picked topic's facts follow, and the page scrolls when they don't all fit.
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    MapHeader()
                    hero(groups, selected, height: heroHeight(width: geo.size.width, height: geo.size.height, slider: !timeline.isEmpty))
                    if !timeline.isEmpty {
                        MapTimeControl(months: timeline.months, asOf: $asOf, count: (shown ?? model.vault.visibleFacts).count)
                    }
                    MapStats()
                    AIChipsRow()
                    NudgeBanners()
                    if let selected { FactsPanel(group: selected, scrolls: false) }
                }
                .padding(.bottom, 16)
            }
        }
    }

    /// At the usual text sizes the map grows into the screen's free height, up to `MapHero.maxStretch` times its
    /// usual shape, leaving room for the title, the slider, the numbers, the chips and the top of the facts. At the
    /// accessibility sizes it keeps its shape and the page scrolls.
    private func heroHeight(width: CGFloat, height: CGFloat, slider: Bool) -> CGFloat? {
        guard !typeSize.isAccessibilitySize, width > 0 else { return nil }
        let usual: CGFloat = width * CGFloat(MapGeometry.height / MapGeometry.width)
        // 78 is the room build 3's header took with its label: without the label (Dec 12) the map keeps build 3's
        // size and what's under it moves up.
        let others: CGFloat = 78 + 52 + 58 + 64 + (slider ? 52 : 0)
        return min(max(usual, height - others), usual * MapHero.maxStretch)
    }

    private func hero(_ groups: [MapGroup], _ selected: MapGroup?, height: CGFloat?) -> some View {
        MapHero(groups: groups, vault: model.vault, filter: model.mapFilter, selectedGroupId: selected?.id,
                animate: model.motionEnabled, debugBoxes: model.launch.debugBoxes, height: height) { id in
            model.selectedGroupId = id
        }
    }

    /// The picked group, or the largest one (ties go to display order).
    private func selectedGroup(in groups: [MapGroup]) -> MapGroup? {
        if let id = model.selectedGroupId, let g = groups.first(where: { $0.id == id }) { return g }
        return groups.enumerated().max { a, b in
            a.element.facts.count != b.element.facts.count ? a.element.facts.count < b.element.facts.count : a.offset > b.offset
        }?.element
    }
}

struct MapHeader: View {
    var body: some View {
        // Profile and settings moved to the Profile tab (Dec 10), so the map gets the room. Just the title, with no
        // "What AI Knows" label above it (Andrew, Dec 12).
        H1("Visual Map of AI's Knowledge")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
    }
}

/// The time slider (Andrew's idea, Dec 10): drag it, or press play, and the map fills in month by month, from what
/// each AI says it learned when. "Now" shows everything, facts without a date included.
struct MapTimeControl: View {
    @Environment(AppModel.self) private var model
    var months: [Month]
    @Binding var asOf: Month?
    var count: Int
    @State private var playing: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 8) {
            Button { playing == nil ? play() : stop() } label: {
                Image(systemName: playing == nil ? "play.fill" : "pause.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Tok.onHeading)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Tok.heading))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playing == nil ? "Play how your map grew" : "Pause")
            .accessibilityIdentifier("playTimeline")
            Slider(value: Binding(get: { position }, set: { move(to: $0) }), in: 0...Double(max(months.count, 1)), step: 1)
                .tint(Tok.heading)
                .accessibilityLabel("Map as of")
                .accessibilityValue("\(label), \(Plural.things(count))")
                .accessibilityIdentifier("timeSlider")
            VStack(alignment: .trailing, spacing: 0) {
                Text(label)
                    .font(Typo.metaMedium)
                    .foregroundStyle(Tok.text)
                Text(Plural.things(count))
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
            }
            .monospacedDigit()
            .lineLimit(1)
            .frame(minWidth: 72, alignment: .trailing)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .onChange(of: model.playMapTimeline, initial: true) { _, go in
            guard go else { return }
            model.playMapTimeline = false
            play()
        }
        .onDisappear { stop() }
    }

    /// 0 is the earliest month; `months.count` is now.
    private var position: Double {
        guard let asOf, let i = months.firstIndex(of: asOf) else { return Double(months.count) }
        return Double(i)
    }

    private var label: String { asOf?.label ?? "Now" }

    private func move(to value: Double) {
        let i = Int(value.rounded())
        asOf = i >= months.count ? nil : months[max(0, i)]
    }

    private func play() {
        stop()
        move(to: 0)
        let steps = months.count
        // About 9 seconds whatever the span, so the map can be seen filling in (Andrew, Dec 11: 4 seconds went too
        // fast; 8 to 11 is right). A span of under 9 months steps once a second; over 80 months, about 9 a second.
        let pause = min(1000, max(110, 9000 / max(steps, 1)))
        playing = Task { @MainActor in
            for i in 1...max(steps, 1) {
                try? await Task.sleep(for: .milliseconds(pause))
                if Task.isCancelled { return }
                move(to: Double(i))
            }
            playing = nil
        }
    }

    private func stop() {
        playing?.cancel()
        playing = nil
    }
}

/// The map's numbers under the map: compact tiles, or one line of text at the accessibility sizes. VoiceOver reads
/// the summary sentence either way.
struct MapStats: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let summary = model.vault.summaryLine(filter: model.mapFilter)
        Group {
            if typeSize.isAccessibilitySize {
                StatLine(stats: stats, summary: summary)
            } else {
                CompactStatRow(stats: stats, summary: summary)
            }
        }
        .accessibilityIdentifier("summaryLine")
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    /// With an AI picked, its number takes the AI's color.
    private var stats: [Stat] {
        model.vault.summaryStats(filter: model.mapFilter).enumerated().map { index, stat in
            Stat(value: "\(stat.value)", label: stat.label,
                 tint: index == 0 ? model.mapFilter.map(Tok.ai) ?? Tok.heading : Tok.heading)
        }
    }
}

struct AIChipsRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "All", color: nil, selected: model.mapFilter == nil) { model.mapFilter = nil }
                    .accessibilityIdentifier("chip-All")
                ForEach(model.vault.importedAIs, id: \.self) { key in
                    let label = model.vault.label(for: key)
                    Chip(title: label, color: Tok.ai(key), selected: model.mapFilter == key) {
                        model.mapFilter = model.mapFilter == key ? nil : key
                    }
                    .accessibilityIdentifier("chip-\(label)")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 1)
        }
        .padding(.top, 8)
    }
}

struct NudgeBanners: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let nudges = model.nudges
        if !nudges.isEmpty {
            VStack(spacing: 8) {
                ForEach(nudges) { nudge in
                    Banner(text: nudge.text, actionTitle: actionTitle(nudge), action: { act(nudge) }, dismiss: { model.dismissNudge(nudge.id) })
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
        }
    }

    private func actionTitle(_ nudge: Nudge) -> String {
        switch nudge.kind {
        case .backup: return "Back up now"
        case .stillReported: return "See the forget list"
        case .overdue: return "See the request"
        case .tidy: return "Tidy up duplicates"
        }
    }

    private func act(_ nudge: Nudge) {
        switch nudge.kind {
        case .backup: model.sheet = .data
        case .stillReported:
            model.openPrivacy([.forgetList])
        case .overdue(let id):
            model.openPrivacy([.requests, .request(id)])
        case .tidy:
            model.openTidy()
        }
    }
}

/// The facts panel under the map: one row per fact in the selected category.
struct FactsPanel: View {
    @Environment(AppModel.self) private var model
    var group: MapGroup
    var scrolls: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                H2(group.title)
                Spacer()
                MetaText("\(group.facts.count) \(group.facts.count == 1 ? "fact" : "facts")")
            }
            .padding(.bottom, 8)
            if scrolls {
                ScrollView { rows }
            } else {
                rows
            }
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
        .background(RoundedRectangle(cornerRadius: 20).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityIdentifier("factsPanel")
    }

    /// A plain stack, not a lazy one: inside the map page's scroll view, a lazy stack let rows near the bottom go
    /// stale when the text size changed, and the accessibility audit read them as text that can't grow (Xcode 27.2).
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(group.facts) { fact in
                FactRow(fact: fact, dimmed: model.mapFilter.map { !fact.isReported(by: $0) } ?? false) {
                    model.sheet = .detail(factId: fact.id)
                }
            }
        }
    }
}

struct FactRow: View {
    @Environment(AppModel.self) private var model
    var fact: Fact
    var dimmed: Bool
    var action: () -> Void

    var body: some View {
        let state = model.vault.displayState(of: fact)
        let keys = model.vault.aiKeys(of: fact)
        Button(action: action) {
            VStack(spacing: 0) {
                RowDivider()
                HStack(alignment: .top, spacing: 10) {
                    AIDots(keys: keys, size: 8, hollow: state == .guessed)
                        .frame(width: 30, alignment: .leading)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fact.text)
                            .font(Typo.row)
                            .foregroundStyle(Tok.text)
                            .lineSpacing(15 * 0.35)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            MetaText(keys.isEmpty ? "Kept by you" : model.vault.aiNames(of: fact))
                            if state == .guessed { Tag(text: "Guessed", style: .guessed) }
                            if state == .confirmed {
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Tok.muted)
                                    .accessibilityLabel("Confirmed")
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 9)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(dimmed ? 0.35 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the fact")
    }
}

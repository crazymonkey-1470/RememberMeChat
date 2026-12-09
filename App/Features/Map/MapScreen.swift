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
                Wordmark()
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

    var body: some View {
        let groups = model.vault.mapGroups()
        let selected = selectedGroup(in: groups)
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(spacing: 0) {
                    MapHeader()
                    hero(groups, selected)
                    MapStats()
                    AIChipsRow()
                    NudgeBanners()
                    if let selected { FactsPanel(group: selected, scrolls: false) }
                }
                .padding(.bottom, 16)
            }
        } else {
            // The map comes first, right under the title; its numbers and the AI chips sit under it.
            VStack(spacing: 0) {
                MapHeader()
                hero(groups, selected)
                MapStats()
                AIChipsRow()
                NudgeBanners()
                if let selected { FactsPanel(group: selected, scrolls: true) }
                Spacer(minLength: 0)
            }
        }
    }

    private func hero(_ groups: [MapGroup], _ selected: MapGroup?) -> some View {
        MapHero(groups: groups, vault: model.vault, filter: model.mapFilter, selectedGroupId: selected?.id,
                animate: model.motionEnabled, debugBoxes: model.launch.debugBoxes) { id in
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
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Wordmark()
                H1("What your AIs know")
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button { model.sheet = .profile } label: {
                    Image(systemName: "person.text.rectangle").font(.system(size: 18)).foregroundStyle(Tok.text)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Copy my profile")
                .accessibilityIdentifier("copyProfileButton")
                Button { model.sheet = .data } label: {
                    Image(systemName: "gearshape").font(.system(size: 18)).foregroundStyle(Tok.text)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Your data")
                .accessibilityIdentifier("yourDataButton")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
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
        }
    }

    private func act(_ nudge: Nudge) {
        switch nudge.kind {
        case .backup: model.sheet = .data
        case .stillReported:
            model.tab = .privacy
            model.privacyPath = [.forgetList]
        case .overdue(let id):
            model.tab = .privacy
            model.privacyPath = [.requests, .request(id)]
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

    private var rows: some View {
        LazyVStack(spacing: 0) {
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

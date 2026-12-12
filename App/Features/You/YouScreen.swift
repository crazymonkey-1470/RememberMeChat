import SwiftUI
import RMCCore

/// The Profile tab (Andrew's idea, Dec 10): a page of pages, like a phone's app menu. Profile, the timeline, privacy and
/// settings live here, so the Map tab can be only the map.
struct YouScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.youPath) {
            YouHome()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: YouRoute.self) { route in
                    Group {
                        switch route {
                        case .profile: ProfilePage()
                        case .grade: GradeScreen()
                        case .timeline: TimelinePage()
                        case .sensitive: SensitivePage()
                        case .compare: ComparePage()
                        case .facts: FactsPage()
                        case .changes: ChangesPage()
                        case .privacy: PrivacyHome()
                        case .service(let key): ServiceFactsView(key: key)
                        case .requests: RequestsListView()
                        case .request(let id): RequestDetailView(requestId: id)
                        case .rights: RightsView()
                        case .forgetList: ForgetListView()
                        case .report: TransparencyReportView()
                        }
                    }
                    .background(Tok.ground.ignoresSafeArea())
                    .toolbarBackground(Tok.ground, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .navigationBarTitleDisplayMode(.inline)
                }
        }
        .tint(Tok.text)
    }
}

/// The tiles. Each one says, in a few words, what's behind it right now.
struct YouHome: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let vault = model.vault
        let now = Date()
        let tiles = [
            TileInfo(route: .timeline, title: "Timeline", icon: "chart.xyaxis.line", subtitle: timelineLine(vault, now: now)),
            TileInfo(route: .sensitive, title: "Sensitive things", icon: "exclamationmark.shield", subtitle: sensitiveLine(vault)),
            TileInfo(route: .compare, title: "Which AI knows you best", icon: "chart.bar.xaxis", subtitle: compareLine(vault)),
            TileInfo(route: .facts, title: "All facts", icon: "magnifyingglass", subtitle: factsLine(vault, now: now)),
            TileInfo(route: .changes, title: "What changed", icon: "arrow.triangle.2.circlepath", subtitle: changesLine(vault)),
            TileInfo(route: .privacy, title: "Privacy", icon: "hand.raised", subtitle: privacyLine(vault, now: now)),
        ]
        let perRow = typeSize.isAccessibilitySize ? 1 : 2
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    H1("Profile").accessibilityIdentifier("youTitle")
                    MetaText("What your AIs know about you, from every side.")
                }

                NavigationLink(value: YouRoute.profile) { ProfileTeaser() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tile-profile")

                // Grade, under the profile (Andrew, Dec 12: it was a tab).
                NavigationLink(value: YouRoute.grade) { GradeRow() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tile-grade")

                // Rows of plain stacks, not a lazy grid: in a lazy grid the lower tiles went stale when the text size
                // changed, and the accessibility audit read their text as unable to grow (Xcode 27.2).
                VStack(spacing: 12) {
                    ForEach(Array(stride(from: 0, to: tiles.count, by: perRow)), id: \.self) { start in
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(tiles[start..<min(start + perRow, tiles.count)]) { info in
                                tile(info.route, info.title, icon: info.icon, subtitle: info.subtitle)
                            }
                        }
                    }
                }

                Button { model.sheet = .data } label: { SettingsRow() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("yourDataButton")
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(Tok.ground.ignoresSafeArea())
    }

    private struct TileInfo: Identifiable {
        var route: YouRoute
        var title: String
        var icon: String
        var subtitle: String
        var id: String { title }
    }

    private func tile(_ route: YouRoute, _ title: String, icon: String, subtitle: String) -> some View {
        NavigationLink(value: route) { YouTile(title: title, subtitle: subtitle, icon: icon) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tile-\(Self.name(route))")
    }

    static func name(_ route: YouRoute) -> String {
        switch route {
        case .profile: return "profile"
        case .timeline: return "timeline"
        case .sensitive: return "sensitive"
        case .compare: return "compare"
        case .facts: return "facts"
        case .changes: return "changes"
        case .privacy: return "privacy"
        default: return "page"
        }
    }

    // MARK: Tile lines

    private func timelineLine(_ vault: Vault, now: Date) -> String {
        let timeline = vault.learnedTimeline(now: now)
        guard !timeline.isEmpty else { return "No dates yet" }
        return "\(timeline.dated) of \(vault.visibleFacts.count) dated"
    }

    private func sensitiveLine(_ vault: Vault) -> String {
        let n = vault.sensitiveCount
        return n == 0 ? "None found" : "\(n) found"
    }

    private func compareLine(_ vault: Vault) -> String {
        let comparison = vault.comparison()
        if let best = comparison.best { return "\(best.label) knows the most" }
        return comparison.columns.count < 2 ? "Add a second AI" : "About the same"
    }

    private func factsLine(_ vault: Vault, now: Date) -> String {
        let stale = vault.freshnessSplit(now: now).stale.count
        return stale == 0 ? "Search everything" : "\(stale) old or one-off"
    }

    private func changesLine(_ vault: Vault) -> String {
        let changes = vault.importedAIs.compactMap { vault.latestChanges(for: $0) }
        guard let latest = changes.max(by: { $0.at < $1.at }) else { return "Ask an AI again" }
        return latest.line
    }

    private func privacyLine(_ vault: Vault, now: Date) -> String {
        RequestCounts.summary(vault.privacyRequests, now: now) ?? "Requests and forgetting"
    }
}

/// One tile: a symbol, a title and a short line about what's inside.
struct YouTile: View {
    var title: String
    var subtitle: String
    var icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconBadge(systemName: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Typo.bodyMedium)
                    .foregroundStyle(Tok.heading)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Tok.border, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// Settings (Your data), a full-width row under the tiles.
struct SettingsRow: View {
    var body: some View {
        WideRow(icon: "gearshape", title: "Settings", subtitle: "Your data: backup, Face ID, reminders and delete")
    }
}

/// Grade, a full-width row under the profile (Dec 12: it was a tab): how many of the AIs' guesses are left to check.
struct GradeRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        WideRow(icon: "rectangle.stack", title: "Grade", subtitle: Self.line(model.vault))
    }

    /// The Grade page's own words once nothing is left.
    static func line(_ vault: Vault) -> String {
        let left = vault.guessDeck().count
        if left > 0 { return "\(left) left to grade" }
        return vault.guessScores().contains { $0.guesses > 0 } ? "You've checked every guess" : "No guesses to check"
    }
}

/// A full-width row of the Profile tab: a symbol, a title, a short line and a chevron.
struct WideRow: View {
    var icon: String
    var title: String
    var subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(systemName: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Typo.bodyMedium).foregroundStyle(Tok.heading)
                Text(subtitle)
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tok.muted)
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Tok.border, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// The wide tile at the top: the profile, with its numbers.
struct ProfileTeaser: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let vault = model.vault
        let visible = vault.visibleFacts
        let guesses = visible.filter { vault.isGuess($0) }.count
        let ais = vault.importedAIs.count
        HStack(spacing: 14) {
            YouNode(diameter: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Your AI profile").font(Typo.h2).foregroundStyle(Tok.heading)
                Text("\(Plural.things(visible.count)) from \(ais) \(ais == 1 ? "AI" : "AIs") · \(guesses) guessed")
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
                    .fixedSize(horizontal: false, vertical: true)
                AIDots(keys: vault.importedAIs, size: 8)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tok.muted)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Tok.raised, Tok.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

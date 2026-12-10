import SwiftUI
import RMCCore

/// A page's title and a short lead under it.
struct PageHeader: View {
    var title: String
    var lead: String
    var identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            H1(title).accessibilityIdentifier(identifier)
            MetaText(lead)
        }
    }
}

// MARK: - Sensitive things

/// Health, money, home, contact details, the people close to you, beliefs and legal matters, in one place, with one
/// way to ask an AI to forget each group.
struct SensitivePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let groups = model.vault.sensitiveGroups()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Sensitive things",
                           lead: "About your health, money, home, how to reach you, the people close to you, beliefs and legal matters. Found on this iPhone by the words in each fact, so check the list: a few may not be sensitive, and some may be missed.",
                           identifier: "sensitiveTitle")
                if groups.isEmpty {
                    BodyText("Nothing on your map looks sensitive.", color: Tok.muted)
                        .card()
                }
                ForEach(groups) { group in
                    CardSection(group.kind.title, icon: group.kind.symbol, trailing: "\(group.facts.count)") {
                        ForEach(group.facts) { fact in
                            FactRow(fact: fact, dimmed: false) { model.sheet = .detail(factId: fact.id) }
                        }
                        Button("Ask an AI to forget these") {
                            model.sheet = .forget(aiKey: nil, factIds: group.facts.map(\.id))
                        }
                        .buttonStyle(.secondary)
                        .padding(.top, 10)
                        .accessibilityIdentifier("forgetSensitive-\(group.kind.rawValue)")
                    }
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Which AI knows you best

struct ComparePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let comparison = model.vault.comparison()
        let scores = model.vault.guessScores()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Which AI knows you best", lead: comparison.headline, identifier: "compareTitle")

                CardSection("How much each one knows", icon: "chart.bar.xaxis") {
                    ForEach(comparison.columns.sorted { $0.total > $1.total }) { column in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Circle().fill(Tok.ai(column.aiKey)).frame(width: 10, height: 10)
                                Text(column.label).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                                Spacer(minLength: 8)
                                MetaText("\(Plural.things(column.total)) · \(column.percentOfAll)%")
                            }
                            ProgressBar(fraction: Double(column.percentOfAll) / 100, tint: Tok.ai(column.aiKey))
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(column.label): \(Plural.things(column.total)), \(column.percentOfAll)% of your map")
                        .accessibilityAddTraits(.isStaticText)
                    }
                    MetaText("Facts more than one AI knows count for each of them, so the shares add up to more than 100%.")
                        .padding(.top, 4)
                }

                if comparison.columns.count > 1 {
                    CardSection("By topic", icon: "square.grid.2x2") {
                        ForEach(comparison.categories) { category in
                            let leader = comparison.leader(in: category)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(category.title).font(Typo.row).foregroundStyle(Tok.text)
                                    Spacer(minLength: 8)
                                    ForEach(comparison.columns) { column in
                                        HStack(spacing: 4) {
                                            Circle().fill(Tok.ai(column.aiKey)).frame(width: 8, height: 8)
                                            Text("\(column.byCategory[category] ?? 0)")
                                                .font(Typo.meta)
                                                .foregroundStyle(Tok.text)
                                                .monospacedDigit()
                                        }
                                    }
                                }
                                if let leader { MetaText("Most: \(leader.label)") }
                            }
                            .padding(.vertical, 8)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(topicLine(category, comparison))
                            // Read as text: as a plain element, the audit took it for a control and found a row
                            // without a "Most:" line (19 pt) too small to tap (Xcode 27.2).
                            .accessibilityAddTraits(.isStaticText)
                        }
                    }
                }

                CardSection("Who guesses best", icon: "scope") {
                    ForEach(scores) { score in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Circle().fill(Tok.ai(score.aiKey)).frame(width: 10, height: 10).accessibilityHidden(true)
                                Text(score.label).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                                Spacer(minLength: 8)
                                if let percent = score.percentRight { MetaText("\(percent)% right") }
                            }
                            MetaText(score.headline)
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                    }
                    if !model.vault.guessDeck().isEmpty {
                        Button("Check the guesses") { model.tab = .grade }
                            .buttonStyle(.secondary)
                            .padding(.top, 8)
                    }
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }

    // RMCCore.Category in full: in the app, a bare Category also matches the Objective-C runtime's Category type.
    private func topicLine(_ category: RMCCore.Category, _ comparison: Comparison) -> String {
        let counts = comparison.columns.map { "\($0.label) \($0.byCategory[category] ?? 0)" }.joined(separator: ", ")
        let leader = comparison.leader(in: category).map { ". Most: \($0.label)" } ?? ""
        return "\(category.title): \(counts)\(leader)"
    }
}

// MARK: - All facts: search, and current vs old

/// Every fact, split into the current picture and the old and one-off things an AI still keeps (Andrew's idea,
/// Dec 10), with search across them. Nothing is hidden: old facts still count and still show on the map.
struct FactsPage: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    var body: some View {
        let now = Date()
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "All facts", lead: "Search everything your AIs know, or clean up the old things they still keep.",
                           identifier: "factsTitle")
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Tok.muted).accessibilityHidden(true)
                    TextField("", text: $query, prompt: Text("Search facts").foregroundStyle(Tok.muted))
                        .font(Typo.body)
                        .foregroundStyle(Tok.text)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .accessibilityLabel("Search facts")
                        .accessibilityIdentifier("factSearch")
                    if searching {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))

                if searching {
                    let found = model.vault.search(query)
                    CardSection(found.count == 1 ? "1 found" : "\(found.count) found", icon: "magnifyingglass") {
                        if found.isEmpty { MetaText("Nothing matches. Try one word.").padding(.vertical, 6) }
                        ForEach(found) { fact in
                            FactRow(fact: fact, dimmed: false) { model.sheet = .detail(factId: fact.id) }
                        }
                    }
                    .accessibilityIdentifier("searchResults")
                } else {
                    let split = model.vault.freshnessSplit(now: now)
                    CardSection("Who it thinks you are", icon: "person", trailing: "\(split.current.count)") {
                        ForEach(split.current) { fact in
                            FactRow(fact: fact, dimmed: false) { model.sheet = .detail(factId: fact.id) }
                        }
                    }
                    CardSection("Old and one-off things it still keeps", icon: "clock.arrow.circlepath", trailing: "\(split.stale.count)") {
                        if split.stale.isEmpty {
                            MetaText("Nothing looks old yet. This uses the dates and how often things came up, which the newest prompt asks for.")
                                .padding(.vertical, 6)
                        } else {
                            MetaText("They still count. If one shouldn't be kept, ask the AI to forget it.")
                                .padding(.bottom, 6)
                        }
                        ForEach(split.stale) { fact in
                            VStack(alignment: .leading, spacing: 0) {
                                FactRow(fact: fact, dimmed: false) { model.sheet = .detail(factId: fact.id) }
                                if let reason = model.vault.staleReason(of: fact, now: now) {
                                    MetaText(reason.text, color: Tok.guessText)
                                        .padding(.leading, 40)
                                        .padding(.bottom, 8)
                                }
                            }
                        }
                        if !split.stale.isEmpty {
                            Button("Ask an AI to forget these") {
                                model.sheet = .forget(aiKey: nil, factIds: split.stale.map(\.id))
                            }
                            .buttonStyle(.secondary)
                            .padding(.top, 10)
                            .accessibilityIdentifier("forgetStale")
                        }
                    }
                    .accessibilityIdentifier("staleFacts")
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - What changed since last time

struct ChangesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let vault = model.vault
        let items = vault.importedAIs.compactMap { vault.latestChanges(for: $0) }.sorted { $0.at > $1.at }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "What changed",
                           lead: "When you ask an AI again, its fresh reply takes the place of the last one. This is the difference.",
                           identifier: "changesTitle")
                if items.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        BodyText("Nothing yet. Ask an AI again to see what it learned, and what it no longer mentions, since last time.")
                        Button("Ask an AI again") { model.tab = .add }
                            .buttonStyle(.primary)
                    }
                    .card()
                }
                ForEach(items, id: \.aiKey) { change in
                    CardSection(vault.label(for: change.aiKey), icon: "arrow.triangle.2.circlepath") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(change.line).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                            MetaText(change.previousAt.map { span(from: $0, to: change.at) } ?? DateText.long(change.at))
                        }
                        .padding(.bottom, 8)
                        let added = change.added.compactMap { vault.fact(withKey: $0) }.filter { !$0.deleted }
                        if !added.isEmpty {
                            SectionLabel("New", icon: "plus.circle").padding(.top, 4)
                            ForEach(added) { fact in
                                FactRow(fact: fact, dimmed: false) { model.sheet = .detail(factId: fact.id) }
                            }
                        }
                        if !change.dropped.isEmpty {
                            SectionLabel("No longer mentions", icon: "minus.circle").padding(.top, 10)
                            ForEach(change.dropped, id: \.key) { dropped in
                                VStack(spacing: 0) {
                                    RowDivider()
                                    Text(dropped.text)
                                        .font(Typo.row)
                                        .foregroundStyle(Tok.muted)
                                        .strikethrough(color: Tok.muted)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.vertical, 9)
                                }
                            }
                            MetaText("Not mentioning something isn't the same as forgetting it: the company may still keep it.")
                                .padding(.top, 6)
                        }
                    }
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }

    /// "From May 2, 2026 to June 9, 2026", or one date when both replies came the same day (it read
    /// "From December 10, 2026 to December 10, 2026" before).
    private func span(from: Date, to: Date) -> String {
        Calendar.current.isDate(from, inSameDayAs: to)
            ? "Both replies from \(DateText.long(to))"
            : "From \(DateText.long(from)) to \(DateText.long(to))"
    }
}

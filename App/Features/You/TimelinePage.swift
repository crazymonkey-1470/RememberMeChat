import SwiftUI
import Charts
import RMCCore

/// "When your AIs learned it" (Andrew's idea, Dec 10): how many things each AI says it knew, month by month, by its
/// own estimate (`since` in the prompt). Swift Charts is part of iOS, so this adds no package. The map's time slider
/// plays the same data as a growing map.
///
/// The AI colors are the app's identity colors, so two pairs sit close for some readers (Muse and Copilot under
/// deuteranopia, ChatGPT and Copilot for everyone, by the dataviz validator). Each AI's line also has its own dash
/// pattern, the readout names every AI in text, and the table under the chart repeats the numbers.
struct TimelinePage: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Date?
    @State private var filter: TimelineFilter = .all

    static let dashes: [[CGFloat]] = [[], [7, 4], [2, 3], [10, 3, 2, 3], [4, 4], [1, 3]]

    var body: some View {
        let now = Date()
        let timeline = model.vault.learnedTimeline(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    H1("When your AIs learned it").accessibilityIdentifier("timelineTitle")
                    MetaText("Each AI's own estimate of when it first learned each thing. Not every fact has a date.")
                }
                if timeline.isEmpty {
                    emptyState
                } else {
                    chartCard(model.vault.learnedTimeline(now: now, filter: filter), all: timeline)
                    startsCard
                    if let line = model.vault.learnedMostLine(year: Month(now).year) {
                        BodyText(line)
                    }
                    Button {
                        model.playMapTimeline = true
                        model.tab = .map
                    } label: {
                        IconLabel("Play it on the map", systemImage: "play.fill")
                    }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("playOnMap")
                    tableCard(timeline)
                }
                checkIns
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }

    /// AIs with at least one dated fact, in import order: the chart's series.
    private func chartAIs(_ timeline: LearnedTimeline) -> [String] {
        model.vault.importedAIs.filter { ai in timeline.points.contains { $0.aiKey == ai } }
    }

    private func dash(for ai: String, in ais: [String]) -> [CGFloat] {
        Self.dashes[(ais.firstIndex(of: ai) ?? 0) % Self.dashes.count]
    }

    /// Mid-month, so the month reads the same in every time zone (the 1st at midnight UTC is still the month before
    /// in the Americas).
    static func plotDate(_ month: Month) -> Date { month.start.addingTimeInterval(14 * 86_400) }

    /// Where each AI's line starts: its first month with anything in it.
    private func starts(_ timeline: LearnedTimeline, ais: [String]) -> [LearnedTimeline.Point] {
        ais.compactMap { ai in timeline.points.first { $0.aiKey == ai && $0.total > 0 } }
    }

    /// Everything, what you told each AI, or what it guessed (Andrew, Dec 11: see when it started inferring).
    private var filterChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(TimelineFilter.allCases) { option in
                Chip(title: option.title, color: nil, selected: filter == option) { filter = option }
                    .accessibilityIdentifier("timelineFilter-\(option.rawValue)")
            }
        }
    }

    /// `all` keeps the AIs, their dashes and the key the same whichever filter is on.
    @ViewBuilder
    private func chartCard(_ timeline: LearnedTimeline, all: LearnedTimeline) -> some View {
        let ais = chartAIs(all)
        let labels = ais.map { model.vault.label(for: $0) }
        let month = selected.map { Month($0) }
        let shown = month ?? timeline.months.last ?? Month(Date())
        VStack(alignment: .leading, spacing: 12) {
            H2(filter.heading).accessibilityIdentifier("timelineHeading")
            filterChips
            if timeline.isEmpty {
                MetaText(filter == .guessed ? "None of your AIs put a date on a guess yet." : "None of your AIs put a date on something you told it yet.",
                         color: Tok.text)
                    .accessibilityIdentifier("timelineFilterEmpty")
            } else {
                chart(timeline, ais: ais, labels: labels, month: month, shown: shown)
            }
            legend(ais)
            MetaText("A dot marks where each AI's line starts. Touch and drag across the chart to read a month.")
        }
        .card()
    }

    @ViewBuilder
    private func chart(_ timeline: LearnedTimeline, ais: [String], labels: [String], month: Month?, shown: Month) -> some View {
        Text(readout(timeline, month: shown, ais: ais))
            .font(Typo.metaMedium)
            .foregroundStyle(Tok.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("timelineReadout")
        Chart {
            // Each line begins at its dot, where the AI says it first learned something; before that there's no line,
            // so lines that haven't started don't lie on top of each other at zero.
            ForEach(timeline.points.filter { $0.total > 0 }) { point in
                LineMark(x: .value("Month", Self.plotDate(point.month)), y: .value("Things", point.total))
                    .foregroundStyle(by: .value("AI", model.vault.label(for: point.aiKey)))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: dash(for: point.aiKey, in: ais)))
                    .interpolationMethod(.stepEnd)
            }
            ForEach(starts(timeline, ais: ais)) { point in
                PointMark(x: .value("Month", Self.plotDate(point.month)), y: .value("Things", point.total))
                    .foregroundStyle(by: .value("AI", model.vault.label(for: point.aiKey)))
                    .symbolSize(60)
            }
            if let month {
                RuleMark(x: .value("Month", Self.plotDate(month)))
                    .foregroundStyle(Tok.muted.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartForegroundStyleScale(domain: labels, range: ais.map { Tok.ai($0) })
        .chartXSelection(value: $selected)
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Tok.border)
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits)).foregroundStyle(Tok.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(Tok.border)
                AxisValueLabel().foregroundStyle(Tok.muted)
            }
        }
        .frame(height: 240)
        // One element for VoiceOver that reads the month shown and steps through the months (swipe up or down),
        // as dragging does. It also covers the axis labels, which the audit flagged as text with no element
        // (Xcode 27.2). The table below has every number too.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(filter.heading)
        .accessibilityValue(readout(timeline, month: shown, ais: ais))
        .accessibilityAdjustableAction { direction in
            let months = timeline.months
            guard !months.isEmpty else { return }
            let index = months.firstIndex(of: shown) ?? months.count - 1
            switch direction {
            case .increment: selected = Self.plotDate(months[min(index + 1, months.count - 1)])
            case .decrement: selected = Self.plotDate(months[max(index - 1, 0)])
            @unknown default: break
            }
        }
        .accessibilityIdentifier("timelineChart")
    }

    /// When each AI started learning about you, and started guessing, in words.
    @ViewBuilder
    private var startsCard: some View {
        let milestones = model.vault.timelineMilestones()
        if !milestones.isEmpty {
            CardSection("When it started", icon: "flag") {
                ForEach(milestones) { m in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(Tok.ai(m.aiKey)).frame(width: 8, height: 8).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.vault.label(for: m.aiKey)).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                            MetaText(Vault.milestoneText(m), color: Tok.text)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("timelineStart")
                }
            }
        }
    }

    /// The chart's key, drawn here and not by Swift Charts: its legend kept one text size whatever the setting (the
    /// accessibility audit flagged it, Xcode 27.2), and it showed only the color. Each entry has its line's dash too.
    private func legend(_ ais: [String]) -> some View {
        FlowLayout(spacing: 12) {
            ForEach(ais, id: \.self) { ai in
                HStack(spacing: 6) {
                    DashSample(color: Tok.ai(ai), dash: dash(for: ai, in: ais))
                    Text(model.vault.label(for: ai)).font(Typo.meta).foregroundStyle(Tok.text)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("timelineLegend")
    }

    /// "Mar 2026: ChatGPT 4 · Claude 2"
    private func readout(_ timeline: LearnedTimeline, month: Month, ais: [String]) -> String {
        let parts = ais.map { ai -> String in
            let total = timeline.points.last { $0.aiKey == ai && $0.month <= month }?.total ?? 0
            return "\(model.vault.label(for: ai)) \(total)"
        }
        return "\(month.label): " + parts.joined(separator: " · ")
    }

    /// The same numbers as a table, with each line's dash pattern.
    private func tableCard(_ timeline: LearnedTimeline) -> some View {
        let ais = chartAIs(timeline)
        return CardSection("By AI", icon: "list.bullet") {
            ForEach(model.vault.importedAIs, id: \.self) { ai in
                let dated = timeline.points.last { $0.aiKey == ai }?.total ?? 0
                let undated = timeline.undated[ai] ?? 0
                HStack(spacing: 10) {
                    DashSample(color: Tok.ai(ai), dash: ais.contains(ai) ? dash(for: ai, in: ais) : [1, 3])
                    Text(model.vault.label(for: ai)).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    Spacer(minLength: 8)
                    MetaText("\(dated) dated · \(undated) without a date")
                        .multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
            }
            MetaText("Facts without a date still count everywhere else. Ask again with the newest prompt to get more dates.")
                .padding(.top, 4)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            H2("No dates yet")
            BodyText("Your AIs haven't said when they learned things. The newest prompt asks for it: ask each AI again and this fills in.")
            Button("Ask an AI again") { model.tab = .add }
                .buttonStyle(.primary)
                .accessibilityIdentifier("timelineAskAgain")
        }
        .card()
    }

    /// The app's own record: how many things each AI listed each time a full reply was added.
    @ViewBuilder
    private var checkIns: some View {
        let points = (model.vault.history ?? []).sorted { $0.at > $1.at }
        if !points.isEmpty {
            CardSection("Your check-ins", icon: "calendar", trailing: "\(points.count)") {
                ForEach(Array(points.prefix(12).enumerated()), id: \.offset) { _, point in
                    HStack(spacing: 10) {
                        Circle().fill(Tok.ai(point.aiKey)).frame(width: 8, height: 8).accessibilityHidden(true)
                        Text(model.vault.label(for: point.aiKey)).font(Typo.row).foregroundStyle(Tok.text)
                        Spacer(minLength: 8)
                        MetaText("\(DateText.short(point.at)) · \(Plural.things(point.facts))")
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
                MetaText("Each time you add a full reply, What AI Knows notes how many things that AI listed. Ask again next month to see it grow.")
                    .padding(.top, 4)
            }
        }
    }
}

/// A short line in an AI's color and dash pattern, as in the chart.
struct DashSample: View {
    var color: Color
    var dash: [CGFloat]

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 5))
            path.addLine(to: CGPoint(x: 27, y: 5))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: dash))
        .frame(width: 28, height: 10)
        .accessibilityHidden(true)
    }
}

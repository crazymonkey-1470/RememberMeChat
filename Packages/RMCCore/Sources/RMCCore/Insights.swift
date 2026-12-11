import Foundation

// Search, "Which AI knows you best", the timeline, the tidy-up nudge and the monthly check-up.

// MARK: - Search

extension Vault {
    /// Visible facts whose text, category or AI names contain every word of `query` (case and accents ignored),
    /// in import order. An empty query matches nothing.
    public func search(_ query: String, registry: ServiceRegistry = .shared) -> [Fact] {
        guard !SearchText.words(query).isEmpty else { return [] }
        return visibleFacts.filter { fact in
            SearchText.matches(query, [fact.text, fact.category.title, aiNames(of: fact, registry: registry)].joined(separator: " "))
        }
    }
}

/// How the app searches everywhere (All facts, and the facts in a privacy request): every word of the query appears
/// in the text, case and accents ignored. An empty query matches nothing.
public enum SearchText {
    public static func words(_ query: String) -> [String] {
        fold(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    public static func matches(_ query: String, _ text: String) -> Bool {
        let words = words(query)
        guard !words.isEmpty else { return false }
        let haystack = fold(text)
        return words.allSatisfy { haystack.contains($0) }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

// MARK: - Which AI knows you best

/// One AI's column in the comparison.
public struct CompareColumn: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var label: String
    /// Visible facts it reports, by category.
    public var byCategory: [Category: Int]
    /// Visible facts it reports.
    public var total: Int
    /// Its share of everything on the map, rounded.
    public var percentOfAll: Int
    public var id: String { aiKey }
}

public struct Comparison: Sendable, Equatable {
    public var columns: [CompareColumn]
    /// Categories with at least one visible fact, in display order.
    public var categories: [Category]
    /// The AI that reports the most of the map, when there's a clear one.
    public var best: CompareColumn?

    /// "Claude knows the most: 64% of everything on your map."
    public var headline: String {
        guard let best else { return columns.count < 2 ? "Add a second AI to compare them." : "They know about as much as each other." }
        return "\(best.label) knows the most: \(best.percentOfAll)% of everything on your map."
    }

    /// The AI that reports the most in a category, when one reports more than the others.
    public func leader(in category: Category) -> CompareColumn? {
        let sorted = columns.sorted { ($0.byCategory[category] ?? 0) > ($1.byCategory[category] ?? 0) }
        guard let first = sorted.first, (first.byCategory[category] ?? 0) > 0 else { return nil }
        if sorted.count > 1, (sorted[1].byCategory[category] ?? 0) == (first.byCategory[category] ?? 0) { return nil }
        return first
    }
}

extension Vault {
    public func comparison(registry: ServiceRegistry = .shared) -> Comparison {
        let visible = visibleFacts
        let n = max(visible.count, 1)
        let columns = importedAIs.map { ai -> CompareColumn in
            let mine = visible.filter { $0.isReported(by: ai) }
            var byCategory: [Category: Int] = [:]
            for fact in mine { byCategory[fact.category, default: 0] += 1 }
            return CompareColumn(aiKey: ai, label: label(for: ai, registry: registry), byCategory: byCategory, total: mine.count,
                                 percentOfAll: (200 * mine.count + n) / (2 * n))
        }
        let categories = Category.allCases.filter { c in visible.contains { $0.category == c } }
        let sorted = columns.sorted { $0.total > $1.total }
        let best = sorted.count > 1 && sorted[0].total > sorted[1].total ? sorted[0] : nil
        return Comparison(columns: columns, categories: categories, best: best)
    }
}

// MARK: - Timeline

/// A calendar month, for the timeline.
public struct Month: Sendable, Hashable, Comparable {
    public var year: Int
    public var month: Int

    public init(year: Int, month: Int) { self.year = year; self.month = month }

    /// The month `date` falls in (UTC).
    public init(_ date: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month], from: date)
        self.init(year: c.year ?? 2000, month: c.month ?? 1)
    }

    /// A year alone counts as its January: the earliest it could be.
    public init(_ date: LearnedDate) { self.init(year: date.year, month: date.month ?? 1) }

    public var next: Month { month == 12 ? Month(year: year + 1, month: 1) : Month(year: year, month: month + 1) }

    /// "Apr 2026"
    public var label: String { LearnedDate(year: year, month: month)?.label ?? "\(year)" }

    /// The first moment of the month (UTC).
    public var start: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date(timeIntervalSince1970: 0)
    }

    public static func < (a: Month, b: Month) -> Bool { (a.year, a.month) < (b.year, b.month) }
}

/// Which facts the timeline counts: everything, what you told the AI, or what it guessed.
public enum TimelineFilter: String, CaseIterable, Sendable, Identifiable {
    case all, told, guessed

    public var id: String { rawValue }

    /// "Everything", "You told it", "It guessed": the same words as the fact tags.
    public var title: String {
        switch self {
        case .all: return "Everything"
        case .told: return "You told it"
        case .guessed: return "It guessed"
        }
    }

    /// The chart's heading.
    public var heading: String {
        switch self {
        case .all: return "Things each AI says it knew, by month"
        case .told: return "Things you told each AI, by month"
        case .guessed: return "Things each AI guessed about you, by month"
        }
    }
}

/// When an AI started learning about you, by its own dates: its first dated fact, its first dated guess, and the
/// month it learned the most.
public struct TimelineMilestone: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var firstLearned: Month?
    public var firstGuess: Month?
    public var busiestMonth: Month?
    public var busiestCount: Int
    /// Dated facts, and how many of them it guessed.
    public var dated: Int
    public var guessed: Int
    public var id: String { aiKey }
}

/// How many facts each AI says it knew by each month, by its own estimates.
public struct LearnedTimeline: Sendable, Equatable {
    public struct Point: Sendable, Equatable, Identifiable {
        public var aiKey: String
        public var month: Month
        /// Facts it says it had learned by the end of this month.
        public var total: Int
        public var id: String { "\(aiKey)-\(month.year)-\(month.month)" }
    }

    /// Every month from the earliest date any AI gave to now, oldest first.
    public var months: [Month]
    public var points: [Point]
    /// Facts each AI gave no date for.
    public var undated: [String: Int]
    /// Facts with a date, for any AI.
    public var dated: Int

    public var isEmpty: Bool { dated == 0 }
}

extension Vault {
    /// True when `aiKey` reported the fact only as a guess.
    public func guessed(_ fact: Fact, by aiKey: String) -> Bool {
        let mine = fact.sources.filter { $0.aiKey == aiKey }
        return !mine.isEmpty && mine.allSatisfy { $0.basis == .inferred }
    }

    /// The timeline from the dates the AIs gave (`since`). Undated facts are counted apart, not placed. The months
    /// run from the earliest date of any fact, whatever the filter, so switching filters keeps the same axis.
    public func learnedTimeline(now: Date, filter: TimelineFilter = .all) -> LearnedTimeline {
        let visible = visibleFacts
        let current = Month(now)
        var earliest = current
        var dated = 0
        for fact in visible { if let s = fact.earliestSince { dated += 1; earliest = min(earliest, Month(s)) } }
        var months: [Month] = []
        var m = earliest
        while m <= current, months.count < 600 { months.append(m); m = m.next }
        var points: [LearnedTimeline.Point] = []
        var undated: [String: Int] = [:]
        if filter != .all { dated = 0 }
        for ai in importedAIs {
            let mine = visible.filter { fact in
                guard fact.isReported(by: ai) else { return false }
                switch filter {
                case .all: return true
                case .told: return !guessed(fact, by: ai)
                case .guessed: return guessed(fact, by: ai)
                }
            }
            let dates = mine.map { $0.since(for: ai).map(Month.init) }
            if filter != .all { dated += dates.compactMap { $0 }.count }
            undated[ai] = dates.filter { $0 == nil }.count
            let known = dates.compactMap { $0 }.sorted()
            guard !known.isEmpty else { continue }
            var i = 0
            for month in months {
                while i < known.count, known[i] <= month { i += 1 }
                points.append(.init(aiKey: ai, month: month, total: i))
            }
        }
        return LearnedTimeline(months: months, points: points, undated: undated, dated: dated)
    }

    /// Each AI's start dates, in import order, for AIs that dated at least one fact.
    public func timelineMilestones() -> [TimelineMilestone] {
        let visible = visibleFacts
        return importedAIs.compactMap { ai in
            let mine = visible.filter { $0.isReported(by: ai) }
            let dated = mine.compactMap { fact in fact.since(for: ai).map { (Month($0), guessed(fact, by: ai)) } }
            guard !dated.isEmpty else { return nil }
            var perMonth: [Month: Int] = [:]
            for (month, _) in dated { perMonth[month, default: 0] += 1 }
            let busiest = perMonth.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }
            let guesses = dated.filter(\.1).map(\.0)
            return TimelineMilestone(aiKey: ai, firstLearned: dated.map(\.0).min(), firstGuess: guesses.min(),
                                     busiestMonth: busiest?.key, busiestCount: busiest?.value ?? 0,
                                     dated: dated.count, guessed: guesses.count)
        }
    }

    /// "Started learning about you in Mar 2024. First guess about you: Jun 2024. Learned the most in Sep 2025 (12 things)."
    public static func milestoneText(_ m: TimelineMilestone) -> String {
        var parts: [String] = []
        if let first = m.firstLearned { parts.append("Started learning about you in \(first.label).") }
        if let guess = m.firstGuess {
            parts.append("First guess about you: \(guess.label).")
        } else {
            parts.append("No dated guesses.")
        }
        if let busiest = m.busiestMonth, m.busiestCount > 1 {
            parts.append("Learned the most in \(busiest.label) (\(Plural.things(m.busiestCount))).")
        }
        return parts.joined(separator: " ")
    }

    /// Facts on the map as of a month: those an AI says it learned by then. Undated facts only show at "now".
    public func factsKnown(asOf month: Month?) -> [Fact] {
        guard let month else { return visibleFacts }
        return visibleFacts.filter { fact in fact.earliestSince.map { Month($0) <= month } ?? false }
    }

    /// "Claude says it learned 30 things about you in 2026." for the AI that learned the most that year, or nil.
    /// `person` is "me" on the results card, which is in the first person.
    public func learnedMostLine(year: Int, about person: String = "you", registry: ServiceRegistry = .shared) -> String? {
        let counts = importedAIs.map { ai in
            (ai, visibleFacts.filter { $0.since(for: ai)?.year == year }.count)
        }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        guard let (ai, n) = counts.first else { return nil }
        return "\(label(for: ai, registry: registry)) says it learned \(Plural.things(n)) about \(person) in \(year)."
    }

    /// The app's own record: each AI's count after each complete reply, oldest first.
    public func historyPoints(for aiKey: String) -> [HistoryPoint] {
        (history ?? []).filter { $0.aiKey == aiKey }
    }
}

// MARK: - Tidy-up nudge and check-up

extension Vault {
    /// Two or more AIs, a map worth tidying, almost nothing in common, and no merge done yet: the same facts are
    /// probably there in different words.
    public var suggestsTidy: Bool {
        let asked = Set(imports.filter { $0.origin == .asked }.map(\.aiKey))
        let visible = visibleFacts
        guard asked.count >= 2, visible.count >= 10, mergeUndo == nil else { return false }
        let shared = visible.filter { Set($0.sources.map(\.aiKey)).count > 1 }.count
        return shared * 20 <= visible.count
    }
}

public enum Checkup {
    public static let everyDays = 30

    /// When to ask the AIs again: a month after the latest reply, or nil before the first.
    public static func due(for vault: Vault) -> Date? {
        guard let last = vault.imports.filter({ $0.origin == .asked }).map(\.importedAt).max() else { return nil }
        return last.addingTimeInterval(Double(everyDays) * 86_400)
    }
}

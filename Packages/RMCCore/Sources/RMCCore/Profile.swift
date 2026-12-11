import Foundation

public enum DateText {
    /// A Gregorian calendar in the given time zone.
    public static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// "2026-12-05"
    public static func ymd(_ date: Date, timeZone: TimeZone = .current) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static let months = ["January", "February", "March", "April", "May", "June", "July",
                                 "August", "September", "October", "November", "December"]
    private static let shortMonths = months.map { String($0.prefix(3)) }

    /// "December 5, 2026"
    public static func long(_ date: Date, timeZone: TimeZone = .current) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return "\(months[(c.month ?? 1) - 1]) \(c.day ?? 1), \(c.year ?? 0)"
    }

    /// "Dec 5, 2026"
    public static func short(_ date: Date, timeZone: TimeZone = .current) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return "\(shortMonths[(c.month ?? 1) - 1]) \(c.day ?? 1), \(c.year ?? 0)"
    }

    /// Whole calendar days from `from` to `to` (negative when `to` is earlier).
    public static func days(from: Date, to: Date, timeZone: TimeZone = .current) -> Int {
        let cal = calendar(timeZone)
        return cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: to)).day ?? 0
    }
}

public struct ProfileOptions: Sendable, Equatable {
    public var includeGuesses: Bool = false
    /// Off: anything the Sensitive page lists is left out (health, money, where you live, how to reach you, the people
    /// close to you, beliefs and legal matters), found the same way, by topic and by the words in the fact.
    public var includeSensitive: Bool = false
    public init(includeGuesses: Bool = false, includeSensitive: Bool = false) {
        self.includeGuesses = includeGuesses; self.includeSensitive = includeSensitive
    }
}

extension Vault {
    /// The "Copy my profile" text (section 7).
    public func profileText(options: ProfileOptions = ProfileOptions(), date: Date, timeZone: TimeZone = .current) -> String {
        var lines = ["About me (from my What AI Knows profile, updated \(DateText.ymd(date, timeZone: timeZone))). Use it to tailor your answers, and ask me if something seems out of date."]
        let included = profileFacts(options: options)
        for category in Category.allCases {
            let items = included.filter { $0.category == category }.map { stripPeriod($0.text) }
            guard !items.isEmpty else { continue }
            lines.append("\(category.title): \(items.joined(separator: "; ")).")
        }
        return lines.joined(separator: "\n")
    }

    /// The facts the profile text holds. It used to leave out only the people, health and values topics, so an
    /// address, an email or a salary filed under another topic was copied (Codex audit, Dec 11).
    public func profileFacts(options: ProfileOptions = ProfileOptions()) -> [Fact] {
        visibleFacts.filter { fact in
            if !options.includeGuesses && displayState(of: fact) == .guessed { return false }
            if !options.includeSensitive && (fact.category.isSensitive || !SensitiveKind.kinds(of: fact).isEmpty) { return false }
            return true
        }
    }

    /// How many sensitive facts the profile text leaves out with these options (guesses counted as the options say).
    public func sensitiveLeftOut(options: ProfileOptions) -> Int {
        guard !options.includeSensitive else { return 0 }
        var all = options
        all.includeSensitive = true
        return profileFacts(options: all).count - profileFacts(options: options).count
    }

    private func stripPeriod(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespaces)
        while s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// The Markdown export: one `##` section per category; rejected and deleted facts are left out.
    public func markdownExport(date: Date, timeZone: TimeZone = .current, registry: ServiceRegistry = .shared) -> String {
        var out = ["# What my AIs know about me", "", "Exported from What AI Knows on \(DateText.ymd(date, timeZone: timeZone)).", ""]
        let visible = visibleFacts
        for category in Category.allCases {
            let items = visible.filter { $0.category == category }
            guard !items.isEmpty else { continue }
            out.append("## \(category.title)")
            out.append("")
            for fact in items {
                let names = aiKeys(of: fact).map { label(for: $0, registry: registry) }.joined(separator: ", ")
                let basis = fact.allInferred ? "guessed" : "told"
                out.append("- \(fact.text) (\(names.isEmpty ? "Kept by you" : names); \(basis))")
            }
            out.append("")
        }
        return out.joined(separator: "\n")
    }
}

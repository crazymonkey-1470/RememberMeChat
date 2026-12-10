import Foundation

// "Who it thinks you are" and "Old and one-off things it still keeps" (Andrew's idea, Dec 10). Nothing is hidden:
// an old one-off fact still counts and still shows on the map, but it's listed apart, as something to clean up.
// The signals are the AI's own: when it says it learned the fact (`since`) and how often it says it came up
// (`mentions`). A fact with neither stays in the current picture.

/// Why a fact looks old or one-off.
public enum StaleReason: Sendable, Equatable {
    /// Came up once, and learned at least `onceAfterMonths` ago.
    case cameUpOnce(since: LearnedDate)
    /// Learned at least `oldAfterMonths` ago and never came up often.
    case old(since: LearnedDate)

    /// "Came up once, in Mar 2025", "Learned in 2024"
    public var text: String {
        switch self {
        case .cameUpOnce(let since): return "Came up once, in \(since.label)"
        case .old(let since): return "Learned in \(since.label)"
        }
    }
}

public enum Freshness {
    /// A fact that came up once is "one-off" when it's at least this old.
    public static let onceAfterMonths = 6
    /// Any fact is "old" at this age unless it came up often.
    public static let oldAfterMonths = 18

    /// Whole months from `date` to the month `now` falls in (UTC). A year alone counts from its July, its middle.
    static func monthsAgo(_ date: LearnedDate, now: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month], from: now)
        return ((c.year ?? 0) * 12 + (c.month ?? 1)) - (date.year * 12 + (date.month ?? 7))
    }
}

extension Vault {
    /// Why a fact belongs with the old and one-off things, or nil when it's part of the current picture. Uses the
    /// earliest date and the highest count any AI gave, so one AI saying "often" keeps it current.
    public func staleReason(of fact: Fact, now: Date) -> StaleReason? {
        guard let since = fact.earliestSince else { return nil }
        let mentions = fact.sources.compactMap(\.mentions)
        let most = mentions.max()
        let age = Freshness.monthsAgo(since, now: now)
        if most == .once, age >= Freshness.onceAfterMonths { return .cameUpOnce(since: since) }
        if age >= Freshness.oldAfterMonths, most != .often { return .old(since: since) }
        return nil
    }

    /// Visible facts split into the current picture and the old and one-off things, each in import order.
    public func freshnessSplit(now: Date) -> (current: [Fact], stale: [Fact]) {
        let visible = visibleFacts
        let stale = visible.filter { staleReason(of: $0, now: now) != nil }
        let ids = Set(stale.map(\.id))
        return (visible.filter { !ids.contains($0.id) }, stale)
    }
}

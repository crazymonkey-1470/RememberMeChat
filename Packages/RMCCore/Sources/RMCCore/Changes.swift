import Foundation

// "What changed since last time": when a fresh reply replaces an AI's last one, what it newly reports and what it
// no longer does. And a dated count after every complete reply, so the timeline can show how much each AI knew
// when, from the app's own records rather than the AI's estimates.

/// What a fresh reply changed for one AI.
public struct ImportChanges: Codable, Sendable, Equatable {
    public var aiKey: String
    /// When the fresh reply came in.
    public var at: Date
    /// When the reply it replaced came in.
    public var previousAt: Date?
    /// Keys of the facts it reports now and didn't before.
    public var added: [String]
    /// Facts it reported before and doesn't now, with their text (a dropped fact may since be gone from the map).
    public var dropped: [DroppedFact]

    public struct DroppedFact: Codable, Sendable, Equatable {
        public var key: String
        public var text: String
    }

    public var isEmpty: Bool { added.isEmpty && dropped.isEmpty }

    /// "4 new things · 2 it no longer mentions"
    public var line: String {
        var parts: [String] = []
        if !added.isEmpty { parts.append("\(added.count) new \(added.count == 1 ? "thing" : "things")") }
        if !dropped.isEmpty { parts.append("\(dropped.count) it no longer mentions") }
        return parts.isEmpty ? "Nothing changed" : parts.joined(separator: " · ")
    }
}

/// How many facts an AI reported in one complete reply.
public struct HistoryPoint: Codable, Sendable, Equatable {
    public var aiKey: String
    public var at: Date
    public var facts: Int
}

extension Vault {
    /// What the replies `older` reported, before a fresh reply replaces them.
    struct Snapshot {
        var facts: [(key: String, text: String, order: Int)]
        var previousAt: Date?
    }

    func snapshot(of older: Set<String>) -> Snapshot? {
        guard !older.isEmpty else { return nil }
        let reported = facts.values.filter { fact in !fact.deleted && fact.sources.contains { older.contains($0.importId) } }
        return Snapshot(facts: reported.map { ($0.key, $0.text, $0.order) },
                        previousAt: imports.filter { older.contains($0.id) }.map(\.importedAt).max())
    }

    /// Records what a complete reply changed against what the replies it replaced reported. A fact counts as dropped by
    /// the same rule the forget tracker uses: not in the reply, not unticked in review (`alsoReported`), and not said
    /// again in other words. So the two never disagree (Codex audit, Dec 11).
    mutating func recordChanges(importId: String, before: Snapshot, aiKey: String, now: Date, alsoReported: Set<String> = []) {
        let beforeKeys = Set(before.facts.map(\.key))
        let after = facts.values.filter { fact in !fact.deleted && fact.sources.contains { $0.importId == importId } }
        let afterKeys = Set(after.map(\.key)).union(alsoReported)
        let afterTexts = after.map(\.text) + Array(alsoReported)
        let added = after.filter { !beforeKeys.contains($0.key) }.sorted { $0.order < $1.order }.map(\.key)
        let dropped = before.facts
            .filter { old in !afterKeys.contains(old.key) && !afterTexts.contains { FactMatch.matches($0, old.text) } }
            .sorted { $0.order < $1.order }
            .map { ImportChanges.DroppedFact(key: $0.key, text: $0.text) }
        var all = changes ?? [:]
        all[aiKey] = ImportChanges(aiKey: aiKey, at: now, previousAt: before.previousAt, added: added, dropped: dropped)
        changes = all
    }

    /// Adds a dated count for a complete reply.
    mutating func recordHistory(importId: String, aiKey: String, now: Date) {
        let count = facts.values.filter { fact in !fact.deleted && fact.sources.contains { $0.importId == importId } }.count
        history = (history ?? []) + [HistoryPoint(aiKey: aiKey, at: now, facts: count)]
    }

    /// The latest changes for an AI, if a fresh reply has replaced an older one.
    public func latestChanges(for aiKey: String) -> ImportChanges? { changes?[aiKey] }
}

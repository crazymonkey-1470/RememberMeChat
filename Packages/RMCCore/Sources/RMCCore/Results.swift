import Foundation

/// The three numbers for one AI (Stage 1): how many things it knows, how many are wrong,
/// and how many aren't shown in its settings.
public struct AIResults: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var label: String
    /// Facts it reported (not deleted), right or wrong.
    public var knows: Int
    public var graded: Int
    /// Graded wrong.
    public var wrong: Int
    /// Graded "Right, but I never told it".
    public var notTold: Int
    /// Reported when asked but not shown on its settings screen. Nil until its settings screen is pasted.
    public var notInSettings: Int?
    /// Graded "Out of date": counted apart from wrong.
    public var outOfDate: Int = 0
    public var id: String { aiKey }

    /// "31 things · 4 wrong · 2 out of date · 6 not in its settings"
    public var line: String {
        var parts = [Plural.things(knows)]
        if graded > 0 { parts.append("\(wrong) wrong") }
        if outOfDate > 0 { parts.append("\(outOfDate) out of date") }
        if let notInSettings { parts.append("\(notInSettings) not in its settings") }
        return parts.joined(separator: " · ")
    }
}

/// The numbers across every AI. Every count here is of distinct facts: one fact two AIs reported counts once.
public struct Results: Sendable, Equatable {
    /// Distinct facts any AI reported (not deleted).
    public var knows: Int
    public var graded: Int
    /// Graded wrong.
    public var wrong: Int
    public var notTold: Int
    /// Distinct facts some AI reported when asked that its pasted settings screen doesn't show; nil when no AI's
    /// settings were pasted.
    public var notInSettings: Int?
    public var perAI: [AIResults]
    /// Graded "Out of date": counted apart from wrong.
    public var outOfDate: Int = 0
    /// Distinct facts some AI marked as its guess, and of those, how many were graded and how many graded wrong.
    public var guesses: Int = 0
    public var guessesGraded: Int = 0
    public var guessesWrong: Int = 0
}

public enum Plural {
    /// "1 thing", "47 things"
    public static func things(_ n: Int) -> String { "\(n) \(n == 1 ? "thing" : "things")" }
}

extension Vault {
    /// Facts this AI reported when asked that its pasted settings screen doesn't show, in import order.
    /// Empty when its settings weren't pasted.
    public func notInSettings(aiKey: String) -> [Fact] {
        let ids = imports.filter { $0.aiKey == aiKey }
        let settings = Set(ids.filter { $0.origin == .settings }.map(\.id))
        guard !settings.isEmpty else { return [] }
        let asked = Set(ids.filter { $0.origin == .asked }.map(\.id))
        return facts.values.filter { fact in
            !fact.deleted && fact.sources.contains { asked.contains($0.importId) }
                && !fact.sources.contains { settings.contains($0.importId) }
        }.sorted { $0.order < $1.order }
    }

    /// True once this AI's settings screen has been pasted.
    public func checkedSettings(aiKey: String) -> Bool { latestImport(for: aiKey, origin: .settings) != nil }

    /// Where a fact was seen, for each AI that reported it: "Shown in settings", "Reported when asked", or both.
    public func origins(of fact: Fact) -> [ImportOrigin] {
        let byId = Dictionary(imports.map { ($0.id, $0.origin) }, uniquingKeysWith: { a, _ in a })
        let found = Set(fact.sources.compactMap { byId[$0.importId] })
        return ImportOrigin.allCases.filter { found.contains($0) }
    }

    public func results(registry: ServiceRegistry = .shared) -> Results {
        var missing: Set<String>?
        let perAI = importedAIs.map { ai -> AIResults in
            let list = facts(reportedBy: ai)
            let graded = list.compactMap { grades[$0.key]?.value }
            var notShown: Int?
            if checkedSettings(aiKey: ai) {
                let ids = notInSettings(aiKey: ai).map(\.id)
                missing = (missing ?? []).union(ids)
                notShown = ids.count
            }
            return AIResults(aiKey: ai, label: label(for: ai, registry: registry), knows: list.count, graded: graded.count,
                             wrong: graded.filter { $0 == .no }.count, notTold: graded.filter { $0 == .notTold }.count,
                             notInSettings: notShown, outOfDate: graded.filter { $0 == .outdated }.count)
        }
        let all = facts.values.filter { !$0.deleted && !$0.sources.isEmpty }
        let graded = all.compactMap { grades[$0.key]?.value }
        let guesses = all.filter(isGuess)
        let guessGrades = guesses.compactMap { grades[$0.key]?.value }
        return Results(knows: all.count, graded: graded.count, wrong: graded.filter { $0 == .no }.count,
                       notTold: graded.filter { $0 == .notTold }.count, notInSettings: missing?.count, perAI: perAI,
                       outOfDate: graded.filter { $0 == .outdated }.count, guesses: guesses.count,
                       guessesGraded: guessGrades.count, guessesWrong: guessGrades.filter { $0 == .no }.count)
    }
}

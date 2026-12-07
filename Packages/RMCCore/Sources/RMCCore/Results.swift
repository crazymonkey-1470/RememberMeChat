import Foundation

/// The three numbers for one AI (Stage 1): how many things it knows, how many are wrong,
/// and how many aren't shown in its settings.
public struct AIResults: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var label: String
    /// Facts it reported (not deleted), right or wrong.
    public var knows: Int
    public var graded: Int
    /// Graded wrong or out of date.
    public var wrong: Int
    /// Graded "Right, but I never told it".
    public var notTold: Int
    /// Reported when asked but not shown on its settings screen. Nil until its settings screen is pasted.
    public var notInSettings: Int?
    public var id: String { aiKey }

    /// "31 things · 4 wrong · 6 not in its settings"
    public var line: String {
        var parts = [Plural.things(knows)]
        if graded > 0 { parts.append("\(wrong) wrong") }
        if let notInSettings { parts.append("\(notInSettings) not in its settings") }
        return parts.joined(separator: " · ")
    }
}

/// The three numbers across every AI.
public struct Results: Sendable, Equatable {
    /// Distinct facts any AI reported (not deleted).
    public var knows: Int
    public var graded: Int
    public var wrong: Int
    public var notTold: Int
    /// Summed over the AIs whose settings were pasted; nil when none were.
    public var notInSettings: Int?
    public var perAI: [AIResults]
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
        let perAI = importedAIs.map { ai -> AIResults in
            let list = facts(reportedBy: ai)
            let graded = list.compactMap { grades[$0.key]?.value }
            return AIResults(aiKey: ai, label: label(for: ai, registry: registry), knows: list.count, graded: graded.count,
                             wrong: graded.filter(\.isWrong).count, notTold: graded.filter { $0 == .notTold }.count,
                             notInSettings: checkedSettings(aiKey: ai) ? notInSettings(aiKey: ai).count : nil)
        }
        let all = facts.values.filter { !$0.deleted && !$0.sources.isEmpty }
        let graded = all.compactMap { grades[$0.key]?.value }
        let checked = perAI.compactMap(\.notInSettings)
        return Results(knows: all.count, graded: graded.count, wrong: graded.filter(\.isWrong).count,
                       notTold: graded.filter { $0 == .notTold }.count,
                       notInSettings: checked.isEmpty ? nil : checked.reduce(0, +), perAI: perAI)
    }
}

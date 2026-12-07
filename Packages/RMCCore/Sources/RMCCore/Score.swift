import Foundation

public struct AIScore: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var label: String
    public var graded: Int
    public var yes: Int
    /// Rounded half up to a whole percent; nil below 3 graded.
    public var percent: Int?
    public var id: String { aiKey }

    public static let minimumGraded = 3

    /// "{g} graded · {p}% right", or "Grade {3 − g} more to score".
    public var line: String {
        if let percent { return "\(graded) graded · \(percent)% right" }
        return "Grade \(AIScore.minimumGraded - graded) more to score"
    }
}

extension Vault {
    /// Per-AI scores, best first: by percent descending, then graded descending. AIs without a percent come last.
    public func scores(registry: ServiceRegistry = .shared) -> [AIScore] {
        let list = importedAIs.map { ai -> AIScore in
            let graded = facts.values.filter { !$0.deleted && $0.isReported(by: ai) && grades[$0.key] != nil }
            let yes = graded.filter { isRight($0.key) }.count
            let g = graded.count
            let percent = g >= AIScore.minimumGraded ? (200 * yes + g) / (2 * g) : nil
            return AIScore(aiKey: ai, label: label(for: ai, registry: registry), graded: g, yes: yes, percent: percent)
        }
        return list.enumerated().sorted { a, b in
            switch (a.element.percent, b.element.percent) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                return a.element.graded != b.element.graded ? a.element.graded > b.element.graded : a.offset < b.offset
            }
        }.map(\.element)
    }

    /// Facts graded no that have at least one inferred source, most recently graded first.
    public func wrongGuesses() -> [Fact] {
        facts.values
            .filter { !$0.deleted && grades[$0.key]?.value == .no && $0.sources.contains { $0.basis == .inferred } }
            .sorted { (grades[$0.key]?.at ?? .distantPast, $1.order) > (grades[$1.key]?.at ?? .distantPast, $0.order) }
    }

    /// The AI that guessed a wrong guess (its first inferred source).
    public func guessingAI(of fact: Fact) -> String? {
        fact.sources.first { $0.basis == .inferred }?.aiKey ?? fact.sources.first?.aiKey
    }

    /// The Grade deck: facts that aren't deleted or graded. Sensitive facts (health, people, values) first,
    /// since those matter most; then, in each part, guessed facts before told ones; within each group,
    /// rotate through AIs so one AI doesn't fill the start.
    public func gradeDeck() -> [Fact] {
        let ungraded = facts.values.filter { !$0.deleted && grades[$0.key] == nil }.sorted { $0.order < $1.order }
        let sensitive = ungraded.filter { $0.category.isSensitive }
        let rest = ungraded.filter { !$0.category.isSensitive }
        return [sensitive, rest].flatMap { part in
            rotate(part.filter { displayState(of: $0) == .guessed }) + rotate(part.filter { displayState(of: $0) != .guessed })
        }
    }

    private func rotate(_ list: [Fact]) -> [Fact] {
        var buckets: [String: [Fact]] = [:]
        for fact in list { buckets[aiKeys(of: fact).first ?? "", default: []].append(fact) }
        let order = importedAIs + buckets.keys.filter { !importedAIs.contains($0) }.sorted()
        var result: [Fact] = []
        var round = 0
        while result.count < list.count {
            for key in order {
                if let bucket = buckets[key], round < bucket.count { result.append(bucket[round]) }
            }
            round += 1
        }
        return result
    }
}

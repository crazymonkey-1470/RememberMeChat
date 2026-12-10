import Foundation

// Grading the guesses (Andrew's idea, Dec 10). A fact you told an AI is usually right by definition, so the swipe
// deck holds only what an AI guessed: that's where it's wrong, and where it shows how well it reads you. What it
// says you told it is a short optional list, for the two things it still catches: out of date, and "I never told it".

/// How one AI's guesses did.
public struct GuessScore: Sendable, Equatable, Identifiable {
    public var aiKey: String
    public var label: String
    /// Facts it marked as guessed (not deleted).
    public var guesses: Int
    public var graded: Int
    /// Graded right (or right, but never told).
    public var right: Int
    /// Graded wrong.
    public var wrong: Int
    /// Graded out of date: right once, so not counted as wrong.
    public var outdated: Int = 0
    /// Facts it says you told it that you marked "I never told it".
    public var claimedTold: Int
    public var id: String { aiKey }

    /// Rounded half up; nil below `AIScore.minimumGraded` graded guesses.
    public var percentRight: Int? {
        graded >= AIScore.minimumGraded ? (200 * right + graded) / (2 * graded) : nil
    }

    /// "ChatGPT guessed 5 things about you. 3 were wrong.", "Claude didn't guess anything: it only repeated what you told it."
    public var headline: String {
        if guesses == 0 { return "\(label) didn't guess anything: it only repeated what you told it." }
        let guessed = "\(label) guessed \(Plural.things(guesses)) about you."
        guard graded > 0 else { return guessed }
        if graded < guesses { return "\(guessed) Of \(graded) checked, \(wrong) \(wrong == 1 ? "was" : "were") wrong." }
        return "\(guessed) \(wrong) \(wrong == 1 ? "was" : "were") wrong."
    }
}

extension Vault {
    /// True when any AI marked the fact as its own guess.
    public func isGuess(_ fact: Fact) -> Bool { fact.sources.contains { $0.basis == .inferred } }

    /// Round 1, the swipe deck: guesses that aren't deleted or graded. Sensitive categories first, then the rest;
    /// within each, AIs take turns so one doesn't fill the start.
    public func guessDeck() -> [Fact] {
        gradeDeck().filter(isGuess)
    }

    /// Round 2: facts every AI says you told it, not deleted, in category order then import order. Graded ones stay
    /// in the list so a mark can be changed.
    public func toldList() -> [Fact] {
        let told = facts.values.filter { !$0.deleted && !$0.sources.isEmpty && !isGuess($0) }
        return Category.allCases.flatMap { category in
            told.filter { $0.category == category }.sorted { $0.order < $1.order }
        }
    }

    /// Each imported AI's guesses, in import order.
    public func guessScores(registry: ServiceRegistry = .shared) -> [GuessScore] {
        importedAIs.map { ai in
            let reported = facts.values.filter { !$0.deleted && $0.isReported(by: ai) }
            let guesses = reported.filter { fact in fact.sources.contains { $0.aiKey == ai && $0.basis == .inferred } }
            let gradedValues = guesses.compactMap { grades[$0.key]?.value }
            let told = reported.filter { fact in fact.sources.contains { $0.aiKey == ai && $0.basis == .stated } }
            let claimed = told.filter { grades[$0.key]?.value == .notTold }.count
            return GuessScore(aiKey: ai, label: label(for: ai, registry: registry), guesses: guesses.count,
                              graded: gradedValues.count, right: gradedValues.filter(\.isRight).count,
                              wrong: gradedValues.filter { $0 == .no }.count,
                              outdated: gradedValues.filter { $0 == .outdated }.count, claimedTold: claimed)
        }
    }
}

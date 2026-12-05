import Foundation

/// What the results card shows. Built only from a vault, so a fact that isn't rejected can't get on it.
public struct ResultsCardData: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public var aiKey: String
        public var label: String
        public var percent: Int
        public var graded: Int
        public var id: String { aiKey }
        /// "{p}% right · {g} facts"
        public var line: String { "\(percent)% right · \(graded) \(graded == 1 ? "fact" : "facts")" }
    }

    public struct WrongGuess: Sendable, Equatable {
        public var factId: String
        public var aiKey: String
        public var aiLabel: String
        public var text: String
        /// "{AI}'s weirdest wrong guess"
        public var heading: String { "\(aiLabel)'s weirdest wrong guess" }
        /// The fact in curly quotes.
        public var quoted: String { "\u{201C}\(text)\u{201D}" }
    }

    public static let title = "How well do AIs know me?"
    public static let footer = "RememberMeChat · See what your AIs know about you"
    public static let maxRows = 5

    public var rows: [Row]
    public var wrongGuess: WrongGuess?

    /// - Parameters:
    ///   - wrongGuessId: the wrong guess to show; nil (or an id that isn't a wrong guess) picks the default, the most recently graded.
    ///   - hideWrongGuess: leave the wrong-guess block off.
    public static func make(from vault: Vault, wrongGuessId: String? = nil, hideWrongGuess: Bool = false,
                            registry: ServiceRegistry = .shared) -> ResultsCardData {
        let rows = vault.scores(registry: registry).compactMap { score -> Row? in
            guard let p = score.percent else { return nil }
            return Row(aiKey: score.aiKey, label: score.label, percent: p, graded: score.graded)
        }.prefix(maxRows)
        var guess: WrongGuess?
        if !hideWrongGuess {
            let wrong = vault.wrongGuesses()
            if let fact = wrong.first(where: { $0.id == wrongGuessId }) ?? wrong.first,
               vault.grades[fact.key]?.value == .no,
               let ai = vault.guessingAI(of: fact) {
                guess = WrongGuess(factId: fact.id, aiKey: ai, aiLabel: vault.label(for: ai, registry: registry), text: fact.text)
            }
        }
        return ResultsCardData(rows: Array(rows), wrongGuess: guess)
    }
}

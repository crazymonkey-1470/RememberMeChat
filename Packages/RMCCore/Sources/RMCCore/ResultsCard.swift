import Foundation

/// What the results card shows: numbers only, plus one wrong guess only if the person picks one.
/// The card is the one thing that leaves the phone, so no fact text gets on it by default.
public struct ResultsCardData: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public var aiKey: String
        public var label: String
        public var knows: Int
        public var id: String { aiKey }
        /// "47 things"
        public var line: String { Plural.things(knows) }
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

    /// The share sheet's subject line.
    public static let title = "What does your AI know about you?"
    /// The question under the numbers: the hook for whoever sees the card.
    public static let question = "What does yours know?"
    public static let footer = "What AI Knows · Free for iPhone · See what your AIs remember"
    public static let maxRows = 5
    public static let maxLines = 5

    /// "ChatGPT thinks it knows", "My AIs think they know"; empty with nothing imported.
    public var lead: String
    /// The big number.
    public var count: Int
    /// "things about me."
    public var tail: String
    /// "ChatGPT thinks it knows 47 things about me." or "My AIs think they know 47 things about me."
    public var headline: String { count == 0 ? "What do AIs know about me?" : "\(lead) \(count) \(tail)" }
    /// Up to five short lines: wrong guesses, never told, not in settings, other wrong facts, out of date, and when the
    /// AIs gave dates, which learned the most this year. Lines with nothing to say are left out.
    public var lines: [String]
    /// One row per AI when there's more than one.
    public var rows: [Row]
    public var wrongGuess: WrongGuess?

    /// The text sent along with the image, for apps that show a caption.
    public var shareMessage: String {
        ([headline] + lines + ["\(Self.question) What AI Knows is free on iPhone, and it never sends your data anywhere."])
            .joined(separator: " ")
    }

    /// The card's words for a set of results.
    public static func words(for results: Results) -> (lead: String, tail: String, lines: [String]) {
        let ais = results.perAI.filter { $0.knows > 0 }
        let one = ais.count == 1 ? ais.first : nil
        let n = results.knows
        guard n > 0 else { return ("", "", []) }
        let lead = one.map { "\($0.label) thinks it knows" } ?? "My AIs think they know"
        let tail = "\(n == 1 ? "thing" : "things") about me."
        let its = one == nil ? "their" : "its"
        var lines: [String] = []
        if results.guessesGraded > 0 {
            let w = results.guessesWrong
            lines.append("\(w) of \(its) \(results.guessesGraded) \(results.guessesGraded == 1 ? "guess" : "guesses") I checked \(w == 1 ? "was" : "were") wrong.")
        }
        if results.notTold > 0 {
            lines.append("\(Plural.things(results.notTold)) I don't remember telling \(one == nil ? "them" : "it").")
        }
        if let m = results.notInSettings, m > 0 {
            lines.append("\(m) \(m == 1 ? "isn't" : "aren't") in \(its) settings.")
        }
        let toldWrong = results.wrong - results.guessesWrong
        if toldWrong > 0 {
            lines.append(results.guessesGraded > 0
                ? "\(toldWrong) more \(toldWrong == 1 ? "is" : "are") wrong."
                : "\(toldWrong) \(toldWrong == 1 ? "is" : "are") wrong.")
        }
        if results.outOfDate > 0 {
            lines.append("\(results.outOfDate) \(results.outOfDate == 1 ? "is" : "are") out of date.")
        }
        return (lead, tail, lines)
    }

    /// - Parameters:
    ///   - wrongGuessId: the wrong guess to show, when `showWrongGuess` is on; nil (or an id that isn't a wrong guess)
    ///     picks the most recently graded.
    ///   - showWrongGuess: put one wrong guess on the card. Off unless the person turns it on.
    ///   - now: the year of "says it learned 30 things about me in 2026".
    public static func make(from vault: Vault, wrongGuessId: String? = nil, showWrongGuess: Bool = false,
                            now: Date = Date(), registry: ServiceRegistry = .shared) -> ResultsCardData {
        let results = vault.results(registry: registry)
        let (lead, tail, graded) = words(for: results)
        var lines = graded
        // The timeline's line worth sharing (Dec 10), from the AIs' own dates: numbers only, like the rest of the card.
        if results.knows > 0, lines.count < maxLines,
           let learned = vault.learnedMostLine(year: Month(now).year, about: "me", registry: registry) {
            lines.append(learned)
        }
        let ais = results.perAI.filter { $0.knows > 0 }
        let rows = ais.count > 1
            ? ais.sorted { $0.knows > $1.knows }.prefix(maxRows).map { Row(aiKey: $0.aiKey, label: $0.label, knows: $0.knows) }
            : []
        var guess: WrongGuess?
        if showWrongGuess {
            let wrong = vault.wrongGuesses()
            if let fact = wrong.first(where: { $0.id == wrongGuessId }) ?? wrong.first,
               vault.grades[fact.key]?.value == .no,
               let ai = vault.guessingAI(of: fact) {
                guess = WrongGuess(factId: fact.id, aiKey: ai, aiLabel: vault.label(for: ai, registry: registry), text: fact.text)
            }
        }
        return ResultsCardData(lead: lead, count: results.knows, tail: tail, lines: lines, rows: Array(rows), wrongGuess: guess)
    }
}

import Foundation

/// Text copied from an AI's own memory settings screen (Stage 1, "Shown in settings"). Unlike a reply, it has no
/// format: one memory per line, often with buttons and headings copied along with it.
public enum SettingsPaste {
    /// Lines that are part of the screen, not memories.
    static let screenWords: Set<String> = [
        "memory", "memories", "saved memories", "manage memories", "manage memory", "manage", "delete", "delete all",
        "search", "search memories", "settings", "personalization", "edit", "done", "close", "cancel", "back",
        "reference saved memories", "reference chat history", "on", "off", "memory summary", "summary",
    ]

    /// Every line of at least two words that isn't part of the screen. Bullets and numbers are dropped. A paragraph
    /// (ChatGPT's memory summary is one) is split into its sentences, one memory each.
    public static func lines(in paste: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in ReplyParser.normalize(paste).components(separatedBy: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            while let first = line.first, "•-*·–—▪◦".contains(first) {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            if let range = line.range(of: #"^\d{1,3}[.)]\s+"#, options: .regularExpression) { line.removeSubrange(range) }
            for sentence in sentences(in: line) {
                let key = Normalize.factKey(sentence)
                guard key.split(separator: " ").count >= 2, !screenWords.contains(key), seen.insert(key).inserted else { continue }
                out.append(sentence)
            }
        }
        return out
    }

    /// The sentences of a line: split after ".", "!" or "?" when a capital letter or a quote starts the next one, so
    /// "e.g. this" and "3.5 years" stay whole. The full stop of each sentence is kept off.
    static func sentences(in line: String) -> [String] {
        let parts = line.replacingOccurrences(of: #"(?<=[A-Za-z0-9)\]][.!?])\s+(?=["“A-Z])"#, with: "\u{1F}", options: .regularExpression)
            .components(separatedBy: "\u{1F}")
        guard parts.count > 1 else { return [line] }
        // "Dr. Smith", "Mr. Lee" and "John F. Kennedy" were split after the title or initial: join them back.
        var joined: [String] = []
        for part in parts {
            let lastWord = joined.last?.split(separator: " ").last.map { $0.lowercased() } ?? ""
            if abbreviations.contains(lastWord) || (lastWord.count == 2 && lastWord.hasSuffix(".")) { joined[joined.count - 1] += " " + part } else { joined.append(part) }
        }
        return joined.map { part in
            var s = part.trimmingCharacters(in: .whitespaces)
            if s.hasSuffix(".") { s.removeLast() }
            return s
        }.filter { !$0.isEmpty }
    }

    static let abbreviations: Set<String> = ["mr.", "mrs.", "ms.", "dr.", "st.", "jr.", "sr.", "prof.", "vs.", "e.g.", "i.e.",
                                             "etc.", "inc.", "co.", "no.", "u.s.", "approx."]

    /// A settings paste ready to apply as `.settings` for the AI picked. Throws `.zeroFacts` when no line looks like a memory,
    /// and `.tooLong` (before reading it) when it's over `ReplyParser.maxBytes`.
    public static func prepare(_ paste: String, aiKey: String, aiLabel: String) throws(ParseError) -> PreparedImport {
        guard !ReplyParser.isTooLong(paste) else { throw .tooLong }
        let facts = lines(in: paste).map { RawFact(text: $0, basis: "stated", source: "saved_memory") }
        let clean = try Cleanup.clean(ParsedReply(memoryAccess: ["saved_memory"], complete: true, facts: facts, shape: .plainList))
        return PreparedImport(aiKey: aiKey, aiLabel: aiLabel, pickedKey: aiKey, pickedLabel: aiLabel, reply: clean,
                              origin: .settings)
    }
}

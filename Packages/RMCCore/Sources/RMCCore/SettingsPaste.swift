import Foundation

/// Text copied from an AI's own memory settings screen (Stage 1, "Shown in settings"). Unlike a reply, it has no
/// format: one memory per line, often with buttons and headings copied along with it.
public enum SettingsPaste {
    /// Lines that are part of the screen, not memories.
    static let screenWords: Set<String> = [
        "memory", "memories", "saved memories", "manage memories", "manage memory", "manage", "delete", "delete all",
        "search", "search memories", "settings", "personalization", "edit", "done", "close", "cancel", "back",
        "reference saved memories", "reference chat history", "on", "off",
    ]

    /// Every line of at least two words that isn't part of the screen. Bullets and numbers are dropped.
    public static func lines(in paste: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in ReplyParser.normalize(paste).components(separatedBy: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            while let first = line.first, "•-*·–—▪◦".contains(first) {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            if let range = line.range(of: #"^\d{1,3}[.)]\s+"#, options: .regularExpression) { line.removeSubrange(range) }
            let key = Normalize.factKey(line)
            guard key.split(separator: " ").count >= 2, !screenWords.contains(key), seen.insert(key).inserted else { continue }
            out.append(line)
        }
        return out
    }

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

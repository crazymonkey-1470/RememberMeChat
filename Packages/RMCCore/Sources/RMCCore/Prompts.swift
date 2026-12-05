import Foundation

/// The bundled prompts (section 10).
public enum Prompts {
    private static func load(_ name: String) -> String {
        var text = Resources.text(name, "txt", "prompts")
        while text.hasSuffix("\n") || text.hasSuffix("\r") { text.removeLast() }
        return text
    }

    public static let master: String = load("master-prompt")
    public static let forgetTemplate: String = load("forget-prompt")
    public static let mergeTemplate: String = load("merge-prompt")

    /// Fills `{{FACTS}}`.
    public static func fill(_ template: String, facts: String) -> String {
        template.replacingOccurrences(of: "{{FACTS}}", with: facts)
    }

    /// The forget prompt with one "• {fact}" line per fact.
    public static func forget(facts: [String]) -> String {
        fill(forgetTemplate, facts: facts.map { "• \($0)" }.joined(separator: "\n"))
    }

    /// The merge prompt with one "f1: text" line per fact.
    public static func merge(lines: [String]) -> String {
        fill(mergeTemplate, facts: lines.joined(separator: "\n"))
    }
}

/// The bundled sample person (copies of the chatgpt, claude and gemini fixtures).
public enum SamplePerson {
    public static let files = ["chatgpt", "claude", "gemini"]

    public static func replies() -> [(key: String, text: String)] {
        files.map { ($0, Resources.text($0, "json", "sample")) }
    }

    /// A vault holding the sample person, imported in order.
    public static func vault(now: Date) -> Vault {
        var vault = Vault(now: now)
        for (key, text) in replies() {
            _ = try? vault.importReply(text, pickedKey: key, now: now)
        }
        return vault
    }

    /// The grading scenario (section 12.3): everything "That's me" except three "Not me",
    /// graded one second apart in import order so the last "Not me" is the most recent.
    public static func applyGradingScenario(to vault: inout Vault, now: Date) {
        let wrong: Set<String> = ["Works in marketing", "Enjoys cooking on weekends", "Has a cat named Biscuit"]
        let facts = vault.facts.values.filter { !$0.deleted }.sorted { $0.order < $1.order }
        let start = now.addingTimeInterval(-Double(facts.count))
        for (i, fact) in facts.enumerated() {
            vault.grade(factId: fact.id, wrong.contains(fact.text) ? .no : .yes, now: start.addingTimeInterval(Double(i)))
        }
        vault.updatedAt = now
    }
}

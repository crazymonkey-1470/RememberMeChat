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
    public static let moreTemplate: String = load("more-prompt")

    /// "Get more": a follow-up for the same chat, asking for the full list again, topic by topic, with a hint for
    /// where that AI keeps more (its `more` line in services.json).
    public static func more(aiKey: String, registry: ServiceRegistry = .shared) -> String {
        let hint = registry.isKnown(aiKey) ? registry.info(for: aiKey).more ?? "" : ""
        return moreTemplate.replacingOccurrences(of: "{{HINT}}", with: hint.isEmpty ? "" : " " + hint)
    }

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

/// The "Open ChatGPT" link on the Add screen. For an AI whose web address reads a prompt from the link, the link
/// carries the master prompt, so the new chat opens with it filled in. For the rest it's the plain website. The app
/// copies the prompt as well, so it can be pasted if the AI's app ignores the link's prompt. Opening a link is the
/// system's job: What AI Knows itself still sends nothing.
public enum PromptLink {
    /// Links that may carry a prompt. ChatGPT and Claude worked on Andrew's iPhone (Dec 10). Grok's is known from user
    /// reports; Copilot's was reported broken in late 2025; Gemini has no documented one. None of the three is documented
    /// by its company, so each needs a device test (DEVICE-TEST). Where a link drops the prompt, nothing is lost: the
    /// prompt is copied too, and the help line says to paste it.
    static let prefill: [String: String] = [
        "chatgpt": "https://chatgpt.com/?q=",
        "claude": "https://claude.ai/new?q=",
        "grok": "https://grok.com/?q=",
        "copilot": "https://copilot.microsoft.com/?q=",
        "gemini": "https://gemini.google.com/app?q=",
    ]

    /// RFC 3986 unreserved characters; everything else is percent-encoded (ASCII only, so it's the same on every platform).
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Whether the link for `key` carries the prompt.
    public static func fillsPrompt(_ key: String) -> Bool { prefill[key] != nil }

    /// The link to open for `key`: with the prompt where the AI takes one, else `website`; nil if there's neither.
    public static func url(for key: String, website: String, prompt: String = Prompts.master) -> URL? {
        if let base = prefill[key], let query = prompt.addingPercentEncoding(withAllowedCharacters: unreserved),
           let url = URL(string: base + query) {
            return url
        }
        return website.isEmpty ? nil : URL(string: website)
    }
}

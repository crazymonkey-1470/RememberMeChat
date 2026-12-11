import Foundation

/// The bundled prompts (section 10).
public enum Prompts {
    private static func load(_ name: String) -> String {
        var text = Resources.text(name, "txt", "prompts")
        while text.hasSuffix("\n") || text.hasSuffix("\r") { text.removeLast() }
        return text
    }

    public static let master: String = load("master-prompt")

    /// The master prompt for one AI: with its `ask` paragraph (services.json) after the paragraph on sources, where
    /// it has one. Claude doesn't search past chats unless asked to, and Gemini uses connected Google apps only when a
    /// question calls for them, so each gets told where to look (Andrew, Dec 11). Every other AI gets `master`.
    public static func master(for aiKey: String, registry: ServiceRegistry = .shared) -> String {
        guard registry.isKnown(aiKey), let ask = registry.info(for: aiKey).ask, !ask.isEmpty,
              let sources = master.range(of: "Use every source"),
              let end = master.range(of: "\n\n", range: sources.upperBound..<master.endIndex) else { return master }
        return String(master[..<end.lowerBound]) + "\n\n" + ask + String(master[end.lowerBound...])
    }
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
/// carries the master prompt, so the new chat opens with it filled in. The app copies the prompt as well, so it can
/// be pasted if the AI's app ignores the link's prompt. Opening a link is the system's job: What AI Knows itself still
/// sends nothing. `AppLinks` decides the order the app tries the AI's app and its website in.
public enum PromptLink {
    /// Links that may carry a prompt. ChatGPT and Claude worked on Andrew's iPhone (Dec 10); Claude's `/new` is one of
    /// the paths its app claims (claude.ai's apple-app-site-association, read Dec 11). Grok's is known from user reports;
    /// Copilot's was reported broken in late 2025. Gemini is no longer here: Google documents no such link and it
    /// didn't fill the prompt on Andrew's iPhone (Dec 11), so "Open Gemini" opens the app and the prompt is pasted.
    /// Where a link drops the prompt, nothing is lost: the prompt is copied too, and the help line says to paste it.
    static let prefill: [String: String] = [
        "chatgpt": "https://chatgpt.com/?q=",
        "claude": "https://claude.ai/new?q=",
        "grok": "https://grok.com/?q=",
        "copilot": "https://copilot.microsoft.com/?q=",
    ]

    /// RFC 3986 unreserved characters; everything else is percent-encoded (ASCII only, so it's the same on every platform).
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Whether the link for `key` carries the prompt.
    public static func fillsPrompt(_ key: String) -> Bool { prefill[key] != nil }

    /// The link to open for `key`: with the prompt where the AI takes one, else `website`; nil if there's neither.
    public static func url(for key: String, website: String, prompt: String = Prompts.master) -> URL? {
        if let base = prefill[key], let query = encode(prompt), let url = URL(string: base + query) {
            return url
        }
        return website.isEmpty ? nil : URL(string: website)
    }

    static func encode(_ text: String) -> String? { text.addingPercentEncoding(withAllowedCharacters: unreserved) }
}

/// One way into an AI's app. A universal link is an https address the AI's app claims: tried "app only", it opens the
/// installed app or does nothing. A scheme (chatgpt://) opens the app if one answers to it, else does nothing.
public enum AppLink: Sendable, Equatable {
    case universal(URL)
    case scheme(URL)
}

/// How "Open ChatGPT" reaches the AI (Andrew, Dec 11: it opened the website though the ChatGPT app was installed, and
/// "Open Gemini" didn't open the Gemini app). The app tries each of `app` in turn and stops at the first that opens an
/// app; if none does, it opens `web` in the browser. Every way in that doesn't work does nothing, so a wrong guess
/// costs nothing, but each is noted with how sure it is. Checked Dec 11; DEVICE-TEST covers each on a real iPhone.
public struct AppLinks: Sendable, Equatable {
    public var app: [AppLink]
    public var web: URL?

    public init(app: [AppLink], web: URL?) { self.app = app; self.web = web }

    /// Universal links and schemes that open each AI's app, for a new chat and for opening the app.
    /// - chatgpt.com: `/?q=` opened the app with the prompt for Andrew (Dec 10) and in a 2025 report; the bare address
    ///   opened the website (Dec 11), so the app is reached by its `chatgpt://` scheme (community reports, not OpenAI).
    /// - claude.ai: the app claims `/new` with any query (its apple-app-site-association), not the bare address.
    ///   `claude://` is documented for the mobile apps by Anthropic; `claude.ai/new` under it only for the desktop app.
    /// - Gemini, Grok, Copilot: their apple-app-site-association files couldn't be read from here, and none of the
    ///   three documents a scheme. `googlegemini://`, `grok://` and `ms-copilot://` are unconfirmed guesses.
    static func paths(_ key: String, prompt: String?) -> (universal: [String], schemes: [String], web: String?) {
        let q = prompt.flatMap(PromptLink.encode).map { "?q=\($0)" } ?? ""
        switch key {
        case "chatgpt":
            return (["https://chatgpt.com/\(q)"], ["chatgpt://"], "https://chatgpt.com/\(q)")
        case "claude":
            return (["https://claude.ai/new\(q)"], ["claude://claude.ai/new\(q)", "claude://"], "https://claude.ai/new\(q)")
        case "gemini":
            return (["https://gemini.google.com/app"], ["googlegemini://"], "https://gemini.google.com/app")
        case "grok":
            return (["https://grok.com/\(q)"], ["grok://"], "https://grok.com/\(q)")
        case "copilot":
            return (["https://copilot.microsoft.com/\(q)"], ["ms-copilot://"], "https://copilot.microsoft.com/\(q)")
        default:
            return ([], [], nil)
        }
    }

    /// Opens the AI's app at a new chat, with the prompt where its link takes one (`PromptLink.prefill`). An AI not
    /// listed here opens `website`.
    public static func newChat(_ key: String, website: String, prompt: String = Prompts.master) -> AppLinks {
        make(key, website: website, prompt: PromptLink.fillsPrompt(key) ? prompt : nil)
    }

    /// Opens the AI's app, for "Check its settings" and the forget steps. No app offers a documented way to open its
    /// settings, so the steps on screen say where to tap.
    public static func open(_ key: String, website: String) -> AppLinks {
        make(key, website: website, prompt: nil)
    }

    private static func make(_ key: String, website: String, prompt: String?) -> AppLinks {
        let paths = paths(key, prompt: prompt)
        let app = paths.universal.compactMap { URL(string: $0).map(AppLink.universal) }
            + paths.schemes.compactMap { URL(string: $0).map(AppLink.scheme) }
        let web = paths.web.flatMap { URL(string: $0) } ?? (website.isEmpty ? nil : URL(string: website))
        return AppLinks(app: app, web: web)
    }
}

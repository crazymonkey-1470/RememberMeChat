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
    /// the paths its app claims (claude.ai's apple-app-site-association, read Dec 11). Grok's is known from user reports.
    /// Gemini didn't take the prompt on Andrew's iPhone (Dec 11) and Copilot's new-chat prefill is unverified, so both
    /// use paste (Codex review, Dec 11). Where a link drops the prompt, nothing is lost: the prompt is copied too, and
    /// the help line says to paste it.
    static let prefill: [String: String] = [
        "chatgpt": "https://chatgpt.com/?q=",
        "claude": "https://claude.ai/new?q=",
        "grok": "https://grok.com/?q=",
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
/// installed app or does nothing. A custom scheme can be claimed by more than one app, so only Claude's bare scheme,
/// which Anthropic documents, is used, as a fallback (Codex review, Dec 11).
public enum AppLink: Sendable, Equatable {
    case universal(URL)
    case scheme(URL)
}

/// How "Open ChatGPT" reaches the AI. The app tries each of `app` in turn and stops at the first that opens an app; if
/// none does, it opens `web` in the browser. DEVICE-TEST covers each on a real iPhone.
public struct AppLinks: Sendable, Equatable {
    public var app: [AppLink]
    public var web: URL?

    public init(app: [AppLink], web: URL?) { self.app = app; self.web = web }

    /// Consumer iOS routes claimed by the vendors' apple-app-site-association files, checked Dec 11, 2026 (Codex).
    /// - ChatGPT: the prompt route `/?q=`, then the claimed `#native` fragment, which opens the app.
    /// - Claude: the app claims `/new` with any query; `claude://` is the documented bare scheme.
    /// - Gemini: the app claims `/chat`; the website is `/app`. No link fills the prompt.
    /// - Grok: the claimed root, with the prompt.
    /// - Copilot: the standalone app claims shares, referrals, joining conversations and tasks, but no new chat, and
    ///   copilot.com belongs to Microsoft 365's app, so it opens the consumer website.
    static func paths(_ key: String, prompt: String?) -> (universal: [String], schemes: [String], web: String?) {
        let q = prompt.flatMap(PromptLink.encode).flatMap { $0.isEmpty ? nil : "?q=\($0)" } ?? ""
        switch key {
        case "chatgpt":
            let root = "https://chatgpt.com/"
            let native = root + "#native"
            return (q.isEmpty ? [native] : [root + q, native], [], root + q)
        case "claude":
            return (["https://claude.ai/new\(q)"], ["claude://"], "https://claude.ai/new\(q)")
        case "gemini":
            return (["https://gemini.google.com/chat"], [], "https://gemini.google.com/app")
        case "grok":
            return (["https://grok.com/\(q)"], [], "https://grok.com/\(q)")
        case "copilot":
            return ([], [], "https://copilot.microsoft.com/")
        default:
            return ([], [], nil)
        }
    }

    /// Muse is in Instagram's messages (Nov 24, 2026, in five countries), where most people will find it, so its chat
    /// opens there (Andrew, Dec 12: "focus on Meta in Instagram the most"). Instagram's app claims every path on
    /// www.instagram.com but a few (its apple-app-site-association, read Dec 12), the inbox included. No link starts
    /// a chat with Muse or fills the prompt, so the prompt is pasted.
    static let chatInApp: [String: (name: String, url: String)] = [
        "muse": ("Instagram", "https://www.instagram.com/direct/inbox/"),
    ]

    /// The app the new chat opens in, when it isn't the AI's own: "Open Instagram" for Muse.
    public static func chatAppName(_ key: String) -> String? { chatInApp[key]?.name }

    /// Opens the AI's app at a new chat, with the prompt where its link takes one (`PromptLink.prefill`). An AI not
    /// listed here opens `website`.
    public static func newChat(_ key: String, website: String, prompt: String = Prompts.master) -> AppLinks {
        if let chat = chatInApp[key], let url = URL(string: chat.url) { return AppLinks(app: [.universal(url)], web: url) }
        return make(key, website: website, prompt: PromptLink.fillsPrompt(key) ? prompt : nil)
    }

    /// Opens the AI's app, for "Check its settings" and the forget steps. No app offers a documented way to open its
    /// settings, so the steps on screen say where to tap. Muse's settings are in the Muse app, so it opens its website
    /// (the App Store page, which offers Open when the app is installed).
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

    /// Whether the fallback is an App Store page rather than a website.
    public var webIsAppStore: Bool { web?.host == "apps.apple.com" }
}

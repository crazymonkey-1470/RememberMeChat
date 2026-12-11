#if DEBUG
import Foundation
import RMCCore

/// Opens a screen for UI tests and screenshots (`-RMCScreen`). Debug builds only.
/// Uses a made-up identity; nothing here is real personal data.
@MainActor
enum DemoData {
    static let name = "Sam Rivera"
    static let email = "sam@example.com"

    static func apply(screen: String, to model: AppModel) {
        switch screen {
        case "map":
            model.tab = .map
        case "map-claude":
            model.tab = .map
            model.mapFilter = "claude"
        case "detail":
            model.tab = .map
            if let id = factId(model, "Prefers short, direct answers") { model.sheet = .detail(factId: id) }
        case "add", "review":
            model.tab = .add
        case "grade":
            model.tab = .grade
        case "card":
            model.tab = .grade
            model.sheet = .resultsCard
        case "reveal":
            model.tab = .map
            model.sheet = .reveal(aiKey: "chatgpt")
        case "settings-check":
            model.tab = .grade
            model.sheet = .settingsCheck(aiKey: "chatgpt")
        case "profile":
            model.open(.profile)
        case "you":
            model.tab = .you
        case "timeline":
            model.open(.timeline)
        case "sensitive":
            model.open(.sensitive)
        case "compare":
            model.open(.compare)
        case "facts":
            model.open(.facts)
        case "changes":
            addChanges(model)
            model.open(.changes)
        case "data", "about":
            model.tab = .map
            model.sheet = .data
        case "forget":
            model.tab = .map
            model.sheet = .forget(aiKey: "gemini", factIds: factId(model, "Has a cat named Biscuit").map { [$0] } ?? [])
        case "privacy":
            addRequests(model)
            model.openPrivacy()
        case "facts-chatgpt":
            model.openPrivacy([.service("chatgpt")])
        case "request-compose":
            model.vault.settings.rememberIdentity = true
            model.vault.settings.name = name
            model.vault.settings.emails["chatgpt"] = email
            model.openPrivacy()
            let keys = ["Works in marketing"].compactMap { text in model.vault.visibleFacts.first { $0.text == text }?.key }
            model.sheet = .request(RequestSeed(aiKey: "chatgpt", factKeys: keys, kinds: [.access, .delete], startAtPreview: true))
        case "request-details":
            // A new request at its first step: ChatGPT's 7 sample facts fold to 5, with a search box (Dec 10).
            model.openPrivacy()
            model.sheet = .request(RequestSeed(aiKey: "chatgpt"))
        case "requests":
            addRequests(model)
            model.openPrivacy([.requests])
        case "request-draft":
            // A draft the person edited and kept ("Not yet"), open on its detail screen (fix/trust 2f).
            addRequests(model)
            let jurisdiction = JurisdictionRegistry.shared.resolve(id: model.vault.settings.jurisdictionId ?? "us-nj")
            let letter = RequestText.letter(vault: model.vault, aiKey: "chatgpt", kinds: [.access], jurisdiction: jurisdiction,
                                            name: name, email: email, factKeys: [])
            let now = Date()
            model.vault.privacyRequests.append(PrivacyRequest(
                id: "demo-draft", aiKey: "chatgpt", kinds: [.access], jurisdictionId: jurisdiction.chosen.id,
                subject: letter.subject, body: letter.body + "\n\nI wrote this line myself.",
                channel: RequestText.channel(for: "chatgpt"), createdAt: now, events: [RequestEvent(at: now, kind: .drafted)]))
            model.openPrivacy([.requests, .request("demo-draft")])
        case "rights":
            model.openPrivacy([.rights])
        case "report-card":
            addRequests(model)
            model.openPrivacy([.report])
        default:
            break
        }
    }

    private static func factId(_ model: AppModel, _ text: String) -> String? {
        model.vault.visibleFacts.first { $0.text == text }?.id
    }

    private static func day(_ offset: Int, from now: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: now) ?? now
    }

    /// Three made-up requests (answered, waiting, overdue) and two forget asks.
    static func addRequests(_ model: AppModel) {
        let now = Date()
        let original = model.vault
        var vault = original
        let jurisdiction = JurisdictionRegistry.shared.resolve(id: vault.settings.jurisdictionId ?? "us-nj")
        func make(_ id: String, _ ai: String, _ kinds: Set<RequestKind>, sentDaysAgo: Int, answeredAfter: Int?) -> PrivacyRequest {
            let sent = day(-sentDaysAgo, from: now)
            let letter = RequestText.letter(vault: original, aiKey: ai, kinds: kinds, jurisdiction: jurisdiction,
                                            name: name, email: email, factKeys: [])
            var events = [RequestEvent(at: day(-1, from: sent), kind: .drafted), RequestEvent(at: sent, kind: .sent)]
            if let answeredAfter { events.append(RequestEvent(at: day(answeredAfter, from: sent), kind: .completed)) }
            return PrivacyRequest(id: id, aiKey: ai, kinds: kinds, jurisdictionId: jurisdiction.chosen.id,
                                  subject: letter.subject, body: letter.body, channel: RequestText.channel(for: ai),
                                  createdAt: day(-1, from: sent), sentAt: sent,
                                  dueAt: Deadlines.due(sentAt: sent, jurisdiction: jurisdiction), events: events)
        }
        let requests = [
            make("demo-openai", "chatgpt", [.access, .delete], sentDaysAgo: 40, answeredAfter: 21),
            make("demo-anthropic", "claude", [.delete], sentDaysAgo: 10, answeredAfter: nil),
            make("demo-google", "gemini", [.access], sentDaysAgo: 50, answeredAfter: nil),
        ]
        vault.privacyRequests = requests
        if let cat = vault.facts.values.first(where: { !$0.deleted && $0.text == "Has a cat named Biscuit" }) {
            vault.askToForget(aiKey: "gemini", factIds: [cat.id], now: day(-9, from: now))
            setStatus(&vault, key: cat.key, .notReported)
        }
        if let work = vault.facts.values.first(where: { !$0.deleted && $0.text == "Works in marketing" }) {
            vault.askToForget(aiKey: "chatgpt", factIds: [work.id], now: day(-9, from: now))
            setStatus(&vault, key: work.key, .stillReported)
        }
        model.vault = vault
    }

    /// A fresh ChatGPT reply that drops one fact and adds two (all made up), so "What changed" has something to show.
    static func addChanges(_ model: AppModel) {
        guard let original = SamplePerson.replies().first(where: { $0.key == "chatgpt" })?.text,
              var object = (try? JSONSerialization.jsonObject(with: Data(original.utf8))) as? [String: Any],
              var facts = object["facts"] as? [[String: Any]] else { return }
        facts.removeAll { ($0["text"] as? String) == "Has a sister in Denver" }
        facts.append(["text": "Runs before work on weekdays", "category": "interests", "scope": "personal", "basis": "stated",
                      "source": "past_chats", "since": "2026-11", "mentions": "a few times"])
        facts.append(["text": "Thinking about a career change", "category": "goals", "scope": "work", "basis": "inferred",
                      "source": "past_chats", "since": "2026-10", "mentions": "once"])
        object["facts"] = facts
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return }
        var vault = model.vault
        _ = try? vault.importReply(text, pickedKey: "chatgpt", now: Date())
        model.vault = vault
    }

    private static func setStatus(_ vault: inout Vault, key: String, _ status: ForgetStatus) {
        guard var request = vault.forgetRequests[key] else { return }
        for i in request.asks.indices { request.asks[i].status = status }
        vault.forgetRequests[key] = request
    }
}
#endif

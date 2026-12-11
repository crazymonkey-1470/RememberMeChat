import Foundation

// MARK: - Jurisdictions

public struct Jurisdiction: Codable, Sendable, Equatable, Identifiable {
    public struct Deadline: Codable, Sendable, Equatable {
        public var days: Int?
        public var extensionDays: Int?
        public var months: Int?
        public var extensionMonths: Int?
        public var typical: Bool?
        public var requested: Bool?
        public var text: String
    }
    public struct Appeal: Codable, Sendable, Equatable {
        public var available: Bool
        public var typical: Bool?
        public var responseDays: Int?
    }
    public struct Complaint: Codable, Sendable, Equatable {
        public var name: String?
        public var url: String?
    }

    public var id: String
    public var label: String
    public var law: String?
    public var lawShort: String?
    public var citeLine: String?
    public var inEffect: Bool
    public var states: [String]?
    public var statesNotYetInEffect: [String]?
    public var deadline: Deadline
    public var appeal: Appeal
    public var complaint: Complaint
    public var rights: [String]
    public var notes: String
    public var sources: [String]
}

struct JurisdictionsFile: Codable {
    var schema: Int
    var lastVerified: String
    var note: String
    var jurisdictions: [Jurisdiction]
}

public struct JurisdictionRegistry: Sendable {
    public let lastVerified: String
    public let note: String
    public let jurisdictions: [Jurisdiction]

    public static let shared: JurisdictionRegistry = {
        do { return try JurisdictionRegistry(data: Resources.data("jurisdictions", "json", "data")) }
        catch { fatalError("jurisdictions.json doesn't decode: \(error)") }
    }()

    public init(data: Data) throws {
        let file = try JSONDecoder().decode(JurisdictionsFile.self, from: data)
        lastVerified = file.lastVerified
        note = file.note
        jurisdictions = file.jurisdictions
    }

    public func jurisdiction(_ id: String) -> Jurisdiction? { jurisdictions.first { $0.id == id } }

    /// Every US state listed under "another US state with a privacy law", including laws not yet in effect.
    public var usStates: [String] {
        guard let j = jurisdiction("us-state") else { return [] }
        return ((j.states ?? []) + (j.statesNotYetInEffect ?? [])).sorted()
    }

    /// Resolves a choice (and state or country) to what the letters and deadlines use.
    /// A state whose law isn't in effect yet behaves like "us-none".
    public func resolve(id: String?, state: String? = nil, country: String? = nil) -> ResolvedJurisdiction {
        let chosen = jurisdiction(id ?? "other") ?? jurisdiction("other")!
        // A state that has its own entry now (Iowa, Utah) but was saved as "another US state" uses its own rules.
        if chosen.id == "us-state", let state, let own = jurisdictions.first(where: { $0.id.hasPrefix("us-") && $0.label == state }) {
            return resolve(id: own.id, country: country)
        }
        if chosen.id == "us-state", let state, chosen.statesNotYetInEffect?.contains(state) == true {
            return ResolvedJurisdiction(chosen: chosen, rules: jurisdiction("us-none")!, state: state, country: country,
                                        note: "\(state)'s law isn't in effect yet.")
        }
        return ResolvedJurisdiction(chosen: chosen, rules: chosen, state: state, country: country, note: nil)
    }
}

/// A jurisdiction choice with {State} filled in.
public struct ResolvedJurisdiction: Sendable, Equatable {
    /// What the person picked.
    public var chosen: Jurisdiction
    /// The rules that apply (differs from `chosen` for a state whose law isn't in effect yet).
    public var rules: Jurisdiction
    public var state: String?
    public var country: String?
    /// "{State}'s law isn't in effect yet."
    public var note: String?

    public var id: String { rules.id }
    public var hasLaw: Bool { rules.lawShort != nil && rules.inEffect }
    public var isGDPR: Bool { rules.id == "eu" || rules.id == "uk" }

    private func fill(_ s: String?) -> String? {
        s.map { $0.replacingOccurrences(of: "{State}", with: state ?? "your state") }
    }

    public var lawShort: String? { hasLaw ? fill(rules.lawShort) : nil }
    public var lawName: String? { hasLaw ? fill(rules.law) : nil }
    public var citeLine: String? { hasLaw ? fill(rules.citeLine) : nil }

    /// State name, country name, "the EU" or "the UK".
    public var place: String {
        switch rules.id {
        case "us-nj": return "New Jersey"
        case "us-ca": return "California"
        case "us-ia": return "Iowa"
        case "us-ut": return "Utah"
        case "us-state": return state ?? "my state"
        case "eu": return (country?.isEmpty == false ? country! : "the EU")
        case "uk": return "the UK"
        default: return state ?? country ?? ""
        }
    }

    /// The letter's deadline line.
    public var deadlineLine: String {
        switch rules.id {
        case "us-nj": return "The New Jersey Data Privacy Act gives you 45 days to respond."
        case "us-ca": return "The CCPA gives you 45 days to respond."
        case "us-ia": return "The Iowa Consumer Data Protection Act gives you 90 days to respond."
        case "us-ut": return "The Utah Consumer Privacy Act gives you 45 days to respond."
        case "us-state": return "Please respond within the time \(state ?? "my state")'s law requires."
        case "eu": return "The GDPR gives you one month to respond."
        case "uk": return "The UK GDPR gives you one month to respond."
        default: return "Please reply within 30 days."
        }
    }

    public var appealAvailable: Bool { rules.appeal.available }
    public var appealDays: Int { rules.appeal.responseDays ?? 45 }

    /// The default "they need more time" extension: days for day-based laws, months for the GDPR.
    public var extensionText: String {
        if let m = rules.deadline.extensionMonths { return "\(m) more \(m == 1 ? "month" : "months")" }
        let d = rules.deadline.extensionDays ?? 30
        return "\(d) more days"
    }
}

// MARK: - Deadlines

public enum Deadlines {
    /// sentAt + days, or + calendar months (clamped to month end) for the GDPR; 30 days when no law applies.
    public static func due(sentAt: Date, jurisdiction: ResolvedJurisdiction, timeZone: TimeZone = .current) -> Date {
        let cal = DateText.calendar(timeZone)
        let d = jurisdiction.rules.deadline
        if let months = d.months { return cal.date(byAdding: .month, value: months, to: sentAt) ?? sentAt }
        return cal.date(byAdding: .day, value: d.days ?? 30, to: sentAt) ?? sentAt
    }

    /// "They need more time": adds extensionDays, or extensionMonths for the GDPR, to the current due date.
    /// `days` overrides the default extension.
    public static func extended(due: Date, jurisdiction: ResolvedJurisdiction, days: Int? = nil, timeZone: TimeZone = .current) -> Date {
        let cal = DateText.calendar(timeZone)
        if let days { return cal.date(byAdding: .day, value: days, to: due) ?? due }
        let d = jurisdiction.rules.deadline
        if let months = d.extensionMonths { return cal.date(byAdding: .month, value: months, to: due) ?? due }
        return cal.date(byAdding: .day, value: d.extensionDays ?? 30, to: due) ?? due
    }
}

// MARK: - Letters

public struct RequestLetter: Sendable, Equatable {
    public var subject: String
    public var body: String
    public init(subject: String, body: String) { self.subject = subject; self.body = body }
}

public enum RequestText {
    /// "Delete · Access" style labels, in a fixed order.
    public static func kindLabel(_ kind: RequestKind) -> String {
        switch kind {
        case .access: return "Access"
        case .delete: return "Delete"
        case .noTraining: return "Stop training"
        case .suppress: return "Stop stating"
        }
    }

    public static func kindsLabel(_ kinds: Set<RequestKind>) -> String {
        RequestKind.allCases.filter(kinds.contains).map(kindLabel).joined(separator: " · ")
    }

    /// Joins with ", " and " and ".
    public static func joinList(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        default: return items.dropLast().joined(separator: ", ") + " and " + items.last!
        }
    }

    /// "send me a copy of my personal data and delete my personal data". With `specificFacts`, a deletion is of
    /// certain facts only ("delete certain facts about me"), as the letter asks.
    public static func kindsText(_ kinds: Set<RequestKind>, specificFacts: Bool = false) -> String {
        joinList(RequestKind.allCases.filter(kinds.contains).map {
            switch $0 {
            case .access: return "send me a copy of my personal data"
            case .delete: return specificFacts ? "delete certain facts about me" : "delete my personal data"
            case .noTraining: return "stop using my data to train your models"
            case .suppress: return "stop stating certain facts about me"
            }
        })
    }

    /// With `specificFacts`, a deletion is of certain facts only, as the letter asks.
    public static func subject(kinds: Set<RequestKind>, jurisdiction: ResolvedJurisdiction, specificFacts: Bool = false) -> String {
        let base: String
        switch (kinds.contains(.access), kinds.contains(.delete), specificFacts) {
        case (true, true, false): base = "Request to access and delete my personal data"
        case (true, true, true): base = "Request to access my personal data and delete certain facts"
        case (true, false, _): base = "Request for a copy of my personal data"
        case (false, true, false): base = "Request to delete my personal data"
        case (false, true, true): base = "Request to delete certain facts about me"
        case (false, false, _): base = "Request about how you use my personal data"
        }
        if let law = jurisdiction.lawShort { return "\(base) – \(law)" }
        return base
    }

    /// The facts a letter to this AI's company may list: only facts with a source from this AI
    /// (or that this AI was asked to forget), in import order. Other AIs' facts are never accepted.
    public static func reportableFacts(vault: Vault, aiKey: String, selectedKeys: [String]) -> [String] {
        let selected = Set(selectedKeys)
        var texts: [String] = []
        var used = Set<String>()
        for fact in vault.facts(reportedBy: aiKey) where selected.contains(fact.key) {
            texts.append(vault.reportedText(of: fact, by: aiKey)); used.insert(fact.key)
        }
        for entry in vault.forgetList() where selected.contains(entry.key) && !used.contains(entry.key)
            && entry.asks.contains(where: { $0.aiKey == aiKey }) {
            texts.append(entry.text); used.insert(entry.key)
        }
        return texts
    }

    /// Builds the request letter (section 10.4).
    public static func letter(vault: Vault, aiKey: String, kinds: Set<RequestKind>, jurisdiction: ResolvedJurisdiction,
                              name: String, email: String, factKeys: [String], timeZone: TimeZone = .current,
                              registry: ServiceRegistry = .shared) -> RequestLetter {
        let product = vault.label(for: aiKey, registry: registry)
        let company = vault.company(for: aiKey, registry: registry)
        let facts = reportableFacts(vault: vault, aiKey: aiKey, selectedKeys: factKeys)
        let gdpr = jurisdiction.isGDPR
        let nameText = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "[Your name]" : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let emailText = email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "[your account email]" : email.trimmingCharacters(in: .whitespacesAndNewlines)

        let intro: String
        if let cite = jurisdiction.citeLine {
            intro = "I'm a \(product) user (account email: \(emailText)) and a resident of \(jurisdiction.place). \(cite), I'm making the following requests about my personal data."
        } else {
            intro = "I'm a \(product) user (account email: \(emailText)). I'm making the following requests about my personal data."
        }

        var items: [String] = []
        if kinds.contains(.access) {
            items.append("Access: please send me a copy of the personal data you hold about me, including my conversations, saved memories and any profile or inferences about me, along with where it came from, who you've shared it with, and how long you'll keep it\(gdpr ? " (Article 15)" : "").")
        }
        if kinds.contains(.delete) {
            // With facts chosen, only those facts: a person who picked one fact to forget hasn't asked to lose their
            // conversations and memories (Codex audit, Dec 11). With none chosen, the whole of it, as the switch says.
            if facts.isEmpty {
                items.append("Deletion: please delete the personal data you hold about me, including my conversations and saved memories\(gdpr ? " (Article 17)" : "").")
            } else {
                let date = vault.latestImport(for: aiKey).map { DateText.long($0.importedAt, timeZone: timeZone) } ?? DateText.long(Date(), timeZone: timeZone)
                var item = "Deletion: please delete these items \(product) told me it knows about me on \(date), from my saved memories and from any profile or inferences you hold about me\(gdpr ? " (Article 17)" : ""):"
                item += facts.map { "\n   • \($0)" }.joined()
                item += "\nThis request is only about these items. Please don't delete my account, my other conversations or my other memories."
                items.append(item)
            }
        }
        if kinds.contains(.suppress) && !facts.isEmpty {
            var item = "Please stop \(product) from stating these items about me in its responses."
            if !kinds.contains(.delete) { item += facts.map { "\n   • \($0)" }.joined() }
            items.append(item)
        }
        if kinds.contains(.noTraining) {
            items.append("Please stop using my personal data and conversations to train or improve your models.\(gdpr ? " I object to this use under Article 21." : "")")
        }
        items.append("Please confirm what you did, and tell me about anything you couldn't do and why.")
        let numbered = items.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")

        let body = """
        Hello \(company) privacy team,

        \(intro)

        \(numbered)

        I'm sending this from the email address on my account. Let me know if you need anything else to confirm it's me.

        \(jurisdiction.deadlineLine)

        Thank you,
        \(nameText)
        """
        return RequestLetter(subject: subject(kinds: kinds, jurisdiction: jurisdiction, specificFacts: !facts.isEmpty), body: body)
    }

    /// How a request is sent: the service's email, its form, or manual for unknown AIs.
    public static func channel(for aiKey: String, registry: ServiceRegistry = .shared) -> RequestChannel {
        let info = registry.isKnown(aiKey) ? registry.info(for: aiKey) : registry.other
        switch info.request.channel {
        case "email": return .email(info.request.email ?? "")
        case "form": return .form(info.request.portal ?? "")
        default: return .manual
        }
    }

    // MARK: Appeal and complaint

    public enum Outcome: Sendable, Equatable { case refused(Date), partly(Date), overdue(due: Date) }

    /// The outcome an appeal can be based on: refused, partly done, or overdue without an answer.
    public static func appealableOutcome(_ request: PrivacyRequest, now: Date, timeZone: TimeZone = .current) -> Outcome? {
        if let e = request.events.last(where: { $0.kind == .refused || $0.kind == .partlyCompleted }) {
            return e.kind == .refused ? .refused(e.at) : .partly(e.at)
        }
        if RequestStatus.of(request, now: now, timeZone: timeZone).isOverdue, let due = request.dueAt { return .overdue(due: due) }
        return nil
    }

    /// The appeal letter (section 10.5); nil where the jurisdiction has no appeal or there's nothing to appeal.
    public static func appeal(request: PrivacyRequest, vault: Vault, jurisdiction: ResolvedJurisdiction, name: String,
                              now: Date, timeZone: TimeZone = .current, registry: ServiceRegistry = .shared) -> RequestLetter? {
        guard jurisdiction.appealAvailable, let outcome = appealableOutcome(request, now: now, timeZone: timeZone),
              let sentAt = request.sentAt else { return nil }
        let company = vault.company(for: request.aiKey, registry: registry)
        let outcomeLine: String
        switch outcome {
        case .refused(let d): outcomeLine = "On \(DateText.long(d, timeZone: timeZone)) you declined it."
        case .partly(let d): outcomeLine = "On \(DateText.long(d, timeZone: timeZone)) you completed only part of it."
        case .overdue(let due): outcomeLine = "I haven't had a response, and the deadline was \(DateText.long(due, timeZone: timeZone))."
        }
        let cite = jurisdiction.citeLine ?? "Under my state's privacy law"
        let nameText = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "[Your name]" : name
        let body = """
        Hello \(company) privacy team,

        On \(DateText.long(sentAt, timeZone: timeZone)) I asked you to \(kindsText(request.kinds, specificFacts: !request.factKeys.isEmpty)). \(outcomeLine)

        \(cite), I'm appealing that decision. Please review it and tell me the result within \(jurisdiction.appealDays) days.

        My original request is below.

        Thank you,
        \(nameText)

        ---
        \(request.body)
        """
        return RequestLetter(subject: "Appeal of your decision on my privacy request", body: body)
    }

    public static func eventLabel(_ kind: RequestEventKind) -> String {
        switch kind {
        case .drafted: return "Drafted"
        case .sent: return "Sent"
        case .acknowledged: return "They confirmed they got it"
        case .askedForID: return "They asked to confirm it's me"
        case .extended: return "They need more time"
        case .completed: return "Done"
        case .partlyCompleted: return "Partly done"
        case .refused: return "They said no"
        case .noResponse: return "No response"
        case .appealed: return "Appealed"
        case .complained: return "Filed a complaint"
        }
    }

    /// The complaint summary copied for regulator forms (section 10.6).
    public static func complaintSummary(request: PrivacyRequest, vault: Vault, jurisdiction: ResolvedJurisdiction,
                                        timeZone: TimeZone = .current, registry: ServiceRegistry = .shared) -> String {
        let product = vault.label(for: request.aiKey, registry: registry)
        let company = vault.company(for: request.aiKey, registry: registry)
        let how: String
        switch request.channel {
        case .email(let address): how = "email to \(address)"
        case .form, .manual: how = "the company's form"
        }
        let sent = request.sentAt.map { DateText.ymd($0, timeZone: timeZone) } ?? "not yet"
        let due = request.dueAt.map { DateText.ymd($0, timeZone: timeZone) } ?? "not set"
        let events = request.events.map { "\(DateText.ymd($0.at, timeZone: timeZone)): \(eventLabel($0.kind))\($0.note.map { " (\($0))" } ?? "")" }
        return """
        Company: \(company) (\(product))
        My request: \(kindsText(request.kinds, specificFacts: !request.factKeys.isEmpty)). Sent \(sent) by \(how).
        Law: \(jurisdiction.lawName ?? "No specific law"). Response was due \(due).
        What happened:
        \(events.joined(separator: "\n"))
        What I want: the company to complete my request.
        """
    }

    // MARK: mailto

    /// `mailto:` URL text with a percent-encoded subject and body (line breaks as %0D%0A).
    public static func mailto(to address: String, subject: String, body: String) -> String {
        let normalizedBody = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
        return "mailto:\(percentEncode(address, keepAt: true))?subject=\(percentEncode(subject))&body=\(percentEncode(normalizedBody))"
    }

    /// Percent-encodes everything except RFC 3986 unreserved characters (and "@" in addresses).
    public static func percentEncode(_ s: String, keepAt: Bool = false) -> String {
        var allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        if keepAt { allowed.insert("@") }
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

// MARK: - Status

public enum RequestStatus: Sendable, Equatable {
    case draft
    case due(Date)
    case overdue(days: Int, due: Date)
    case event(RequestEventKind, Date)

    /// Outcomes that end the wait for an answer.
    public static let answeredKinds: Set<RequestEventKind> = [.completed, .partlyCompleted, .refused]
    private static let finalKinds: Set<RequestEventKind> = [.completed, .partlyCompleted, .refused, .noResponse, .appealed, .complained]

    public static func of(_ request: PrivacyRequest, now: Date, timeZone: TimeZone = .current) -> RequestStatus {
        guard request.sentAt != nil else { return .draft }
        if let last = request.events.last, finalKinds.contains(last.kind) { return .event(last.kind, last.at) }
        if let due = request.dueAt {
            let days = DateText.days(from: due, to: now, timeZone: timeZone)
            if days > 0 { return .overdue(days: days, due: due) }
            return .due(due)
        }
        if let last = request.events.last { return .event(last.kind, last.at) }
        return .draft
    }

    public var isOverdue: Bool { if case .overdue = self { return true }; return false }

    /// "Due Jan 19, 2027", "Overdue by 3 days", or the last event.
    public func text(timeZone: TimeZone = .current) -> String {
        switch self {
        case .draft: return "Draft"
        case .due(let d): return "Due \(DateText.short(d, timeZone: timeZone))"
        case .overdue(let days, _): return "Overdue by \(days) \(days == 1 ? "day" : "days")"
        case .event(let kind, _): return RequestText.eventLabel(kind)
        }
    }
}

extension PrivacyRequest {
    /// The date of the first answer (done, partly done or no), if any.
    public var answeredAt: Date? { events.first { RequestStatus.answeredKinds.contains($0.kind) }?.at }
}

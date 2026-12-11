import Foundation

/// The "My transparency report" card: counts only, never fact text.
public struct TransparencyReportData: Sendable, Equatable {
    public struct CompanyLine: Sendable, Equatable, Identifiable {
        public var id: String           // the privacy request id
        public var company: String
        /// "answered in 21 days", "not answered after 40 days", "waiting, due Jan 19, 2027"
        public var outcome: String
        public var daysToAnswer: Int?
        /// "OpenAI · answered in 21 days"
        public var line: String { "\(company) · \(outcome)" }
    }

    public var aisChecked: Int
    public var facts: Int
    /// Graded wrong; out of date is counted apart, as on the results card.
    public var wrong: Int
    public var outOfDate: Int = 0
    public var forgetAsked: Int
    public var forgetNotReported: Int
    public var forgetStillReported: Int
    public var requestsSent: Int
    public var requestsAnswered: Int
    public var requestsOverdue: Int
    public var companyLines: [CompanyLine]

    public static let footer = "What AI Knows · Free for iPhone · See what your AIs remember"

    /// "{k} AIs checked · {f} facts · {w} wrong", then " · {o} out of date" when there are any.
    public var headline: String {
        let line = "\(aisChecked) \(aisChecked == 1 ? "AI" : "AIs") checked · \(facts) \(facts == 1 ? "fact" : "facts") · \(wrong) wrong"
        return outOfDate > 0 ? line + " · \(outOfDate) out of date" : line
    }

    /// "{n} no longer reported · {m} still reported"
    public var forgetLine: String { "\(forgetNotReported) no longer reported · \(forgetStillReported) still reported" }

    public static func make(from vault: Vault, now: Date, timeZone: TimeZone = .current,
                            registry: ServiceRegistry = .shared) -> TransparencyReportData {
        let asks = vault.forgetRequests.values.flatMap(\.asks)
        let sent = vault.privacyRequests.filter { $0.sentAt != nil }
        var lines: [CompanyLine] = []
        var overdue = 0
        var answered = 0
        for request in sent.sorted(by: { ($0.sentAt ?? .distantPast) < ($1.sentAt ?? .distantPast) }) {
            let company = vault.company(for: request.aiKey, registry: registry)
            let status = RequestStatus.of(request, now: now, timeZone: timeZone)
            if status.isOverdue { overdue += 1 }
            if let answer = request.answeredAt, let s = request.sentAt {
                answered += 1
                let days = DateText.days(from: s, to: answer, timeZone: timeZone)
                lines.append(CompanyLine(id: request.id, company: company, outcome: "answered in \(days) \(days == 1 ? "day" : "days")", daysToAnswer: days))
            } else if let s = request.sentAt {
                let days = DateText.days(from: s, to: now, timeZone: timeZone)
                let outcome: String
                if status.isOverdue { outcome = "not answered after \(days) \(days == 1 ? "day" : "days")" }
                else if let due = request.dueAt { outcome = "waiting, due \(DateText.short(due, timeZone: timeZone))" }
                else { outcome = "waiting" }
                lines.append(CompanyLine(id: request.id, company: company, outcome: outcome, daysToAnswer: nil))
            }
        }
        return TransparencyReportData(
            aisChecked: vault.importedAIs.count,
            facts: vault.visibleFacts.count,
            wrong: vault.facts.values.filter { !$0.deleted && vault.grades[$0.key]?.value == .no }.count,
            outOfDate: vault.facts.values.filter { !$0.deleted && vault.grades[$0.key]?.value == .outdated }.count,
            forgetAsked: asks.filter { $0.status == .asked }.count,
            forgetNotReported: asks.filter { $0.status == .notReported }.count,
            forgetStillReported: asks.filter(\.status.isReported).count,
            requestsSent: sent.count,
            requestsAnswered: answered,
            requestsOverdue: overdue,
            companyLines: lines)
    }

    /// Every line of text the card can show (used to check no fact text appears).
    public func allText(excluding: Set<String> = []) -> [String] {
        [headline, forgetLine, TransparencyReportData.footer] + companyLines.filter { !excluding.contains($0.id) }.map(\.line)
    }
}

/// A shareable receipt for one privacy request. No facts, ever.
public struct RequestReceipt: Sendable, Equatable {
    public var headline: String
    public var outcome: String

    public static func make(request: PrivacyRequest, vault: Vault, now: Date, timeZone: TimeZone = .current,
                            registry: ServiceRegistry = .shared) -> RequestReceipt {
        let company = vault.company(for: request.aiKey, registry: registry)
        let date = request.sentAt ?? request.createdAt
        let headline = "I asked \(company) to \(RequestText.kindsText(request.kinds, specificFacts: !request.factKeys.isEmpty)) on \(DateText.long(date, timeZone: timeZone))"
        let outcome: String
        if request.events.contains(where: { $0.kind == .partlyCompleted }) {
            outcome = "Partly done"
        } else if let answer = request.answeredAt {
            let d = DateText.days(from: date, to: answer, timeZone: timeZone)
            outcome = "Answered in \(d) \(d == 1 ? "day" : "days")"
        } else {
            let d = DateText.days(from: date, to: now, timeZone: timeZone)
            outcome = "Not answered after \(d) \(d == 1 ? "day" : "days")"
        }
        return RequestReceipt(headline: headline, outcome: outcome)
    }
}

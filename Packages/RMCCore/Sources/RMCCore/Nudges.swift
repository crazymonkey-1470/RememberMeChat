import Foundation

/// A dismissible banner on the Map (section 8.13).
public struct Nudge: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        case backup
        case stillReported(aiKey: String)
        case overdue(requestId: String)
        /// Several AIs, almost nothing in common: offer Tidy up duplicates.
        case tidy
    }
    public var id: String
    public var kind: Kind
    public var text: String
}

public enum Nudges {
    public static let backupAfterDays = 14
    public static let showAgainAfterDays = 3

    /// The nudges that apply now, minus those dismissed in the last 3 days.
    public static func current(vault: Vault, now: Date, isSample: Bool = false, timeZone: TimeZone = .current,
                               registry: ServiceRegistry = .shared) -> [Nudge] {
        var list: [Nudge] = []
        if !isSample && !vault.visibleFacts.isEmpty {
            let stale: Bool
            if let last = vault.settings.lastBackupAt {
                stale = now.timeIntervalSince(last) > Double(backupAfterDays) * 86_400
            } else {
                stale = vault.imports.count >= 2
            }
            if stale {
                list.append(Nudge(id: "backup", kind: .backup,
                                  text: "Back up your map. If you lose this iPhone, a backup is how you get it back."))
            }
        }
        if !isSample && vault.suggestsTidy {
            list.append(Nudge(id: "tidy", kind: .tidy,
                              text: "Your AIs may say the same things in different words. Tidy up duplicates to see what they have in common."))
        }
        for (ai, count) in vault.stillReportedCounts() {
            let name = vault.label(for: ai, registry: registry)
            list.append(Nudge(id: "still:\(ai)", kind: .stillReported(aiKey: ai),
                              text: "\(name) still reports \(count) \(count == 1 ? "thing" : "things") you asked it to forget."))
        }
        for request in vault.privacyRequests {
            if case .overdue(_, let due) = RequestStatus.of(request, now: now, timeZone: timeZone) {
                let company = vault.company(for: request.aiKey, registry: registry)
                list.append(Nudge(id: "overdue:\(request.id)", kind: .overdue(requestId: request.id),
                                  text: "\(company) hasn't answered your request. It was due \(DateText.short(due, timeZone: timeZone))."))
            }
        }
        return list.filter { nudge in
            guard let dismissed = vault.settings.dismissed[nudge.id] else { return true }
            return now.timeIntervalSince(dismissed) >= Double(showAgainAfterDays) * 86_400
        }
    }
}

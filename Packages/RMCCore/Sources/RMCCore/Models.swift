import Foundation

/// Fact categories. The case order is the display order everywhere.
public enum Category: String, Codable, CaseIterable, Sendable, Identifiable {
    case identity, work, skills, projects, goals, preferences, people, interests, values, health, other

    public var id: String { rawValue }

    /// "Identity", "Work", … for headings, pills and the profile text.
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// People, health and values are left out of the profile unless the person includes them.
    public var isSensitive: Bool { self == .people || self == .health || self == .values }
}

public enum Basis: String, Codable, Sendable { case stated, inferred }

public enum SourceKind: String, Codable, CaseIterable, Sendable {
    case saved_memory, custom_instructions, past_chats, this_chat
    /// Apps and accounts linked to the AI: Gemini's Google apps (Search, Gmail, YouTube), Meta's linked accounts.
    case connected_apps

    /// "saved memory", "custom instructions", "past chats", "this chat".
    public var label: String { rawValue.replacingOccurrences(of: "_", with: " ") }
}

public enum Scope: String, Codable, Sendable { case personal, work }

public struct Vault: Codable, Sendable, Equatable {
    public var schema: Int = 1
    public var createdAt: Date
    public var updatedAt: Date
    public var imports: [ImportRecord]
    public var facts: [String: Fact]                    // by id
    public var nextOrder: Int                           // insertion counter; facts keep import order
    public var grades: [String: Grade]                  // by fact key, survives re-imports and deletes
    public var forgetRequests: [String: ForgetRequest]  // by fact key, kept after no AI reports the fact
    public var privacyRequests: [PrivacyRequest]
    public var settings: Settings
    public var mergeUndo: [String: Fact]?               // M8 only
    /// Fact keys the last merge copied a grade onto. Files saved before Dec 11 2026 have none.
    public var mergeAddedGrades: [String]?
    /// What the latest fresh reply changed, by AI key. Files saved before Dec 10 2026 have none.
    public var changes: [String: ImportChanges]?
    /// A dated count after each complete reply, oldest first. Files saved before Dec 10 2026 have none.
    public var history: [HistoryPoint]?

    public init(now: Date = Date()) {
        createdAt = now
        updatedAt = now
        imports = []
        facts = [:]
        nextOrder = 0
        grades = [:]
        forgetRequests = [:]
        privacyRequests = []
        settings = Settings()
        mergeUndo = nil
        changes = nil
        history = nil
    }
}

public struct Grade: Codable, Sendable, Equatable {
    public var value: GradeValue
    public var at: Date
    public init(value: GradeValue, at: Date) { self.value = value; self.at = at }
}

/// The person's answer for a fact. The raw values of `yes` and `no` predate the other two, so old vaults read as before.
public enum GradeValue: String, Codable, Sendable, CaseIterable {
    /// "Right"
    case yes
    /// "Wrong"
    case no
    /// "Out of date": it was true once.
    case outdated
    /// "Right, but I never told it"
    case notTold

    /// Right, or right but never told.
    public var isRight: Bool { self == .yes || self == .notTold }
    /// Wrong, or out of date. Hidden from the map like a wrong fact.
    public var isWrong: Bool { self == .no || self == .outdated }

    /// The button and the answer as shown: "Right", "Wrong", "Out of date", "Right, but I never told it".
    public var label: String {
        switch self {
        case .yes: return "Right"
        case .no: return "Wrong"
        case .outdated: return "Out of date"
        case .notTold: return "Right, but I never told it"
        }
    }
}

/// How a paste reached the app. Shown on each fact as where it was seen.
public enum ImportOrigin: String, Codable, Sendable, CaseIterable {
    /// A reply to the app's prompt: "Reported when asked".
    case asked
    /// Copied from the AI's own memory settings screen: "Shown in settings".
    case settings

    public var label: String {
        switch self {
        case .asked: return "Reported when asked"
        case .settings: return "Shown in settings"
        }
    }
}

public struct ImportRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var aiKey: String
    public var aiLabel: String
    public var importedAt: Date
    public var memoryAccess: [SourceKind]
    public var complete: Bool
    // The paste itself is never kept: Review is the save boundary, so only the facts the person ticked are saved.
    // Vaults and backups saved before Dec 9 2026 have a `rawText` here; it's dropped when they're read.
    /// Vaults saved before this field existed read as `.asked`.
    public var origin: ImportOrigin

    public init(id: String, aiKey: String, aiLabel: String, importedAt: Date, memoryAccess: [SourceKind], complete: Bool,
                origin: ImportOrigin = .asked) {
        self.id = id; self.aiKey = aiKey; self.aiLabel = aiLabel; self.importedAt = importedAt
        self.memoryAccess = memoryAccess; self.complete = complete; self.origin = origin
    }

    enum CodingKeys: String, CodingKey { case id, aiKey, aiLabel, importedAt, memoryAccess, complete, origin }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        aiKey = try c.decode(String.self, forKey: .aiKey)
        aiLabel = try c.decode(String.self, forKey: .aiLabel)
        importedAt = try c.decode(Date.self, forKey: .importedAt)
        memoryAccess = try c.decode([SourceKind].self, forKey: .memoryAccess)
        complete = try c.decode(Bool.self, forKey: .complete)
        origin = try c.decodeIfPresent(ImportOrigin.self, forKey: .origin) ?? .asked
    }
}

public struct Fact: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var key: String
    public var text: String
    public var edited: Bool
    public var category: Category
    public var scope: Scope
    public var order: Int
    public var sources: [FactSource]
    public var deleted: Bool
    public var keptByYou: Bool
    public var createdAt: Date

    public init(id: String, key: String, text: String, edited: Bool = false, category: Category, scope: Scope, order: Int,
                sources: [FactSource], deleted: Bool = false, keptByYou: Bool = false, createdAt: Date) {
        self.id = id; self.key = key; self.text = text; self.edited = edited; self.category = category
        self.scope = scope; self.order = order; self.sources = sources; self.deleted = deleted
        self.keptByYou = keptByYou; self.createdAt = createdAt
    }

    /// Distinct AI keys that report this fact, in the order their sources were added.
    public var aiKeys: [String] {
        var seen = Set<String>()
        return sources.compactMap { seen.insert($0.aiKey).inserted ? $0.aiKey : nil }
    }

    public func isReported(by aiKey: String) -> Bool { sources.contains { $0.aiKey == aiKey } }

    /// True when every source says the AI guessed it (and there is at least one source).
    public var allInferred: Bool { !sources.isEmpty && sources.allSatisfy { $0.basis == .inferred } }

    /// The earliest date `aiKey` gives for learning this, or nil if it gave none.
    public func since(for aiKey: String) -> LearnedDate? {
        sources.filter { $0.aiKey == aiKey }.compactMap(\.since).min()
    }

    /// The earliest date any AI gives for learning this.
    public var earliestSince: LearnedDate? { sources.compactMap(\.since).min() }
}

public struct FactSource: Codable, Sendable, Equatable {
    public var importId: String
    public var aiKey: String
    public var basis: Basis
    public var source: SourceKind
    public var originalText: String
    /// When the AI says it first learned the fact: its own estimate, nil when it didn't say or couldn't tell.
    public var since: LearnedDate?
    /// How often it has come up, by the AI's account.
    public var mentions: Mentions?

    public init(importId: String, aiKey: String, basis: Basis, source: SourceKind, originalText: String, since: LearnedDate? = nil,
                mentions: Mentions? = nil) {
        self.importId = importId; self.aiKey = aiKey; self.basis = basis; self.source = source; self.originalText = originalText
        self.since = since; self.mentions = mentions
    }

    enum CodingKeys: String, CodingKey { case importId, aiKey, basis, source, originalText, since, mentions }

    /// Files saved before `since` existed have none; an unreadable one is dropped rather than failing the whole file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        importId = try c.decode(String.self, forKey: .importId)
        aiKey = try c.decode(String.self, forKey: .aiKey)
        basis = try c.decode(Basis.self, forKey: .basis)
        source = try c.decode(SourceKind.self, forKey: .source)
        originalText = try c.decode(String.self, forKey: .originalText)
        since = (try? c.decodeIfPresent(LearnedDate.self, forKey: .since)) ?? nil
        mentions = (try? c.decodeIfPresent(Mentions.self, forKey: .mentions)) ?? nil
    }
}

/// How often a fact has come up, by the AI's own account.
public enum Mentions: String, Codable, Sendable, CaseIterable, Comparable {
    case once, few, often

    /// "once", "a few times", "often"
    public var label: String {
        switch self {
        case .once: return "once"
        case .few: return "a few times"
        case .often: return "often"
        }
    }

    private static let words: [String: Mentions] = [
        "once": .once, "one time": .once, "1 time": .once, "single": .once, "one off": .once, "one-off": .once, "rarely": .once,
        "a few times": .few, "few times": .few, "few": .few, "a few": .few, "several": .few, "several times": .few,
        "sometimes": .few, "occasionally": .few, "twice": .few, "some": .few, "a couple of times": .few,
        "often": .often, "frequently": .often, "many": .often, "many times": .often, "regularly": .often, "repeatedly": .often,
        "a lot": .often, "very often": .often, "always": .often, "constantly": .often,
    ]

    /// Reads what an AI wrote: the words above, or a count (1 is once, 2 to 5 a few, more is often). Nil otherwise.
    public static func parse(_ raw: String?) -> Mentions? {
        guard let raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: ".!"))
        if let hit = words[s] { return hit }
        if let n = Int(s.split(separator: " ").first ?? "") {
            switch n {
            case 1: return .once
            case 2...5: return .few
            case 6...: return .often
            default: return nil
            }
        }
        return nil
    }

    public static func < (a: Mentions, b: Mentions) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// A month, or only a year, that an AI gives for when it first learned a fact ("2026-04" or "2026"). Saved as that text.
public struct LearnedDate: Codable, Sendable, Hashable, Comparable {
    public var year: Int
    /// 1 to 12, or nil when only the year is known.
    public var month: Int?

    public init?(year: Int, month: Int? = nil) {
        guard LearnedDate.years.contains(year), month.map({ (1...12).contains($0) }) ?? true else { return nil }
        self.year = year; self.month = month
    }

    /// Years taken as real. Anything outside is a typo or a made-up date.
    static let years = 2000...2100

    private static let monthNames = ["january", "february", "march", "april", "may", "june", "july", "august", "september",
                                     "october", "november", "december"]

    /// Reads what an AI wrote, leniently: "2026-04", "2026-04-15", "2026/4", "04/2026", "Apr 2026", "April, 2026",
    /// "2026", "early 2026" (the year). Nil for "unknown", blanks, the template's placeholder and anything else.
    public static func parse(_ raw: String?) -> LearnedDate? {
        guard let raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty, s.count <= 40, !s.contains("<") else { return nil }
        let tokens = s.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        var year: Int?, month: Int?, numbers: [Int] = []
        for token in tokens {
            if let n = Int(token), token.count <= 4 {
                if token.count == 4 { if year == nil { year = n } else { return nil } } else { numbers.append(n) }
            } else if token.count >= 3, let i = monthNames.firstIndex(where: { $0.hasPrefix(token) }) {
                if month != nil { return nil }
                month = i + 1
            } else if token.allSatisfy(\.isNumber) {
                return nil
            }
        }
        guard let year else { return nil }
        // "2026-04" and "2026-04-15": the first number after the year is the month. "04/2026": the number before it.
        if month == nil, let first = numbers.first {
            guard (1...12).contains(first) else { return nil }
            month = first
        }
        return LearnedDate(year: year, month: month)
    }

    /// "Apr 2026", or "2026".
    public var label: String {
        guard let month else { return String(year) }
        return "\(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][month - 1]) \(year)"
    }

    /// "2026-04", or "2026".
    public var text: String { month.map { String(format: "%04d-%02d", year, $0) } ?? String(year) }

    /// A year alone sorts before that year's months: it could be any of them.
    public static func < (a: LearnedDate, b: LearnedDate) -> Bool {
        a.year != b.year ? a.year < b.year : (a.month ?? 0) < (b.month ?? 0)
    }

    /// Later than the month `now` falls in (UTC), with a month to spare for time zones: an AI can't have learned it yet.
    public func isAfter(_ now: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month], from: now)
        let current = (parts.year ?? 0) * 12 + (parts.month ?? 1)
        return year * 12 + (month ?? 1) > current + 1
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let date = LearnedDate.parse(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a month or year: \(text)"))
        }
        self = date
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }
}

public struct ForgetRequest: Codable, Sendable, Equatable {
    public var text: String
    public var asks: [ForgetAsk]
    public init(text: String, asks: [ForgetAsk]) { self.text = text; self.asks = asks }
}

public struct ForgetAsk: Codable, Sendable, Equatable {
    public var aiKey: String
    public var at: Date
    public var status: ForgetStatus
    public var checklist: [String: Bool]   // cleanup steps ticked, by step id

    public init(aiKey: String, at: Date, status: ForgetStatus = .asked, checklist: [String: Bool] = [:]) {
        self.aiKey = aiKey; self.at = at; self.status = status; self.checklist = checklist
    }
}

public enum ForgetStatus: String, Codable, Sendable {
    case asked, notReported, stillReported
    /// Not reported in one complete reply, then reported again in a later one.
    case cameBack

    /// The AI's latest complete reply still has it: still reported, or back again.
    public var isReported: Bool { self == .stillReported || self == .cameBack }
}

public struct PrivacyRequest: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var aiKey: String
    public var kinds: Set<RequestKind>
    public var jurisdictionId: String
    public var stateName: String?
    public var countryName: String?
    public var factKeys: [String]
    public var subject: String
    public var body: String
    public var channel: RequestChannel
    public var createdAt: Date
    public var sentAt: Date?
    public var dueAt: Date?
    public var events: [RequestEvent]
    public var notes: String

    public init(id: String, aiKey: String, kinds: Set<RequestKind>, jurisdictionId: String, stateName: String? = nil,
                countryName: String? = nil, factKeys: [String] = [], subject: String, body: String, channel: RequestChannel,
                createdAt: Date, sentAt: Date? = nil, dueAt: Date? = nil, events: [RequestEvent] = [], notes: String = "") {
        self.id = id; self.aiKey = aiKey; self.kinds = kinds; self.jurisdictionId = jurisdictionId
        self.stateName = stateName; self.countryName = countryName; self.factKeys = factKeys
        self.subject = subject; self.body = body; self.channel = channel; self.createdAt = createdAt
        self.sentAt = sentAt; self.dueAt = dueAt; self.events = events; self.notes = notes
    }
}

public enum RequestKind: String, Codable, CaseIterable, Sendable { case access, delete, noTraining, suppress }

public enum RequestChannel: Codable, Sendable, Equatable { case email(String), form(String), manual }

public struct RequestEvent: Codable, Sendable, Equatable {
    public var at: Date
    public var kind: RequestEventKind
    public var note: String?
    public init(at: Date, kind: RequestEventKind, note: String? = nil) { self.at = at; self.kind = kind; self.note = note }
}

public enum RequestEventKind: String, Codable, Sendable, CaseIterable {
    case drafted, sent, acknowledged, askedForID, extended, completed, partlyCompleted, refused, noResponse, appealed, complained
}

public struct Settings: Codable, Sendable, Equatable {
    public var motion: Bool = true
    public var appLock: Bool = false
    public var includeInBackups: Bool = true
    public var rememberIdentity: Bool = false
    public var name: String?
    public var emails: [String: String] = [:]   // by aiKey
    public var jurisdictionId: String?
    public var stateName: String?
    public var countryName: String?
    public var lastBackupAt: Date?
    public var dismissed: [String: Date] = [:]
    /// Remind me to ask my AIs again a month after the latest reply. Nil (off) in files saved before Dec 10 2026.
    public var checkupReminder: Bool?
    /// "light" or "dark" keeps the app in that mode; nil, the default, follows the iPhone's own setting (Dec 11 2026).
    public var appearance: String?

    public init() {}
}

/// Worked out from grades and sources; never stored.
public enum DisplayState: String, Sendable, Equatable {
    case rejected, confirmed, guessed, told
}

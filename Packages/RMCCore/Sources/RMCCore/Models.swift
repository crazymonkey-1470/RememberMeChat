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
}

public struct FactSource: Codable, Sendable, Equatable {
    public var importId: String
    public var aiKey: String
    public var basis: Basis
    public var source: SourceKind
    public var originalText: String

    public init(importId: String, aiKey: String, basis: Basis, source: SourceKind, originalText: String) {
        self.importId = importId; self.aiKey = aiKey; self.basis = basis; self.source = source; self.originalText = originalText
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

    public init() {}
}

/// Worked out from grades and sources; never stored.
public enum DisplayState: String, Sendable, Equatable {
    case rejected, confirmed, guessed, told
}

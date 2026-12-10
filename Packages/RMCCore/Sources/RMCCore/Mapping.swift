import Foundation

/// Which reply keys mean which field (phase 2, section 6.2). Keys match case-insensitively,
/// ignoring spaces, `_` and `-`; the first name in each list is the canonical key and wins.
enum FieldKeys {
    static let facts = ["facts", "memories", "items", "knowledge", "factlist"]
    static let ai = ["ai", "assistant", "model", "product"]
    static let memoryAccess = ["memoryaccess", "sourcesused", "memorysources"]
    static let text = ["text", "fact", "statement", "content", "description", "value", "detail", "item", "memory", "note"]
    static let category = ["category", "type", "topic", "group", "area", "section", "kind"]
    static let basis = ["basis", "howknown", "origin", "provenance", "sourcetype"]
    static let source = ["source", "where", "from"]
    static let scope = ["scope", "context"]
    static let since = ["since", "learned", "learnedon", "firstlearned", "datelearned", "when", "date", "firstseen"]
    static let mentions = ["mentions", "mentioned", "frequency", "howoften", "timesmentioned", "occurrences", "times"]

    /// "Memory_Access" and "memory access" both become "memoryaccess".
    static func normalize(_ key: String) -> String {
        String(key.lowercased().unicodeScalars.filter { $0 != " " && $0 != "_" && $0 != "-" }.map(Character.init))
    }

    /// An object's values by normalized key; a repeated key keeps the first.
    static func normalized(_ object: JSONObject) -> [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        for (key, value) in object {
            let k = normalize(key)
            if out[k] == nil { out[k] = value }
        }
        return out
    }

    /// The value of the first name in `names` that the object has.
    static func lookup(_ fields: [String: JSONValue], _ names: [String]) -> JSONValue? {
        for name in names { if let v = fields[name] { return v } }
        return nil
    }

    static func lookup(_ object: JSONObject, _ names: [String]) -> JSONValue? {
        lookup(normalized(object), names)
    }

    /// The field a table column header means ("Fact" is text, "Type" is category), or nil.
    static func field(forHeader header: String) -> FactField? {
        let k = normalize(header.replacingOccurrences(of: "*", with: ""))
        for field in FactField.allCases where field.keys.contains(k) { return field }
        return nil
    }
}

/// The fields of one fact.
enum FactField: CaseIterable {
    case text, category, basis, source, scope, since, mentions

    var keys: [String] {
        switch self {
        case .text: return FieldKeys.text
        case .category: return FieldKeys.category
        case .basis: return FieldKeys.basis
        case .source: return FieldKeys.source
        case .scope: return FieldKeys.scope
        case .since: return FieldKeys.since
        case .mentions: return FieldKeys.mentions
        }
    }

    var path: WritableKeyPath<RawFact, String?> {
        switch self {
        case .text: return \.text
        case .category: return \.category
        case .basis: return \.basis
        case .source: return \.source
        case .scope: return \.scope
        case .since: return \.since
        case .mentions: return \.mentions
        }
    }

    /// True when the value means something for this field (text always does).
    func accepts(_ value: String) -> Bool {
        switch self {
        case .text: return true
        case .category: return FieldValues.category(value) != nil
        case .basis: return FieldValues.basis(value) != nil
        case .source: return FieldValues.source(value) != nil
        case .scope: return FieldValues.scope(value) != nil
        case .since: return LearnedDate.parse(value) != nil
        case .mentions: return Mentions.parse(value) != nil
        }
    }

    static let tagged: [FactField] = [.category, .basis, .source, .scope]
}

/// Which values mean which category, basis, source and scope (section 6.2).
enum FieldValues {
    static let basisTable: [String: Basis] = table([
        .stated: ["stated", "explicit", "explicitly stated", "told", "user stated", "user provided", "provided", "direct",
                  "directly stated", "you told me", "confirmed", "said"],
        .inferred: ["inferred", "implicit", "implied", "guessed", "guess", "assumed", "assumption", "deduced", "derived",
                    "likely", "inference", "estimated", "observed"],
    ])

    static let sourceTable: [String: SourceKind] = table([
        .saved_memory: ["saved memory", "memory", "memories", "saved memories", "persistent memory", "long term memory", "bio",
                        "memory summary", "summary", "saved info", "saved information", "memory file", "memory md", "memory.md"],
        .custom_instructions: ["custom instructions", "instructions", "profile", "user profile", "personalization"],
        .past_chats: ["past chats", "chat history", "conversation history", "previous conversations", "past conversations",
                      "history", "prior chats", "reference chat history"],
        .this_chat: ["this chat", "current chat", "this conversation", "current conversation", "session"],
        .connected_apps: ["connected apps", "connected app", "connected accounts", "linked accounts", "linked apps", "apps",
                          "google apps", "personal intelligence", "search history", "web history", "gmail", "youtube",
                          "integrations", "connectors", "extensions"],
    ])

    static let categoryTable: [String: Category] = table([
        .identity: ["identity", "personal", "personal info", "personal information", "about", "about me", "bio", "background",
                    "demographics", "location", "name", "basics"],
        .work: ["work", "job", "career", "profession", "occupation", "employment", "workplace", "professional"],
        .skills: ["skills", "skill", "expertise", "knowledge", "abilities", "languages", "education", "learning"],
        .projects: ["projects", "project", "side projects", "ongoing projects"],
        .goals: ["goals", "goal", "aspirations", "plans", "objectives", "ambitions", "intentions"],
        .preferences: ["preferences", "preference", "likes", "dislikes", "style", "communication", "communication style", "tastes"],
        .people: ["people", "relationships", "relationship", "family", "friends", "contacts", "social"],
        .interests: ["interests", "interest", "hobbies", "hobby", "leisure", "activities", "pastimes", "entertainment"],
        .values: ["values", "beliefs", "principles", "worldview", "opinions"],
        .health: ["health", "wellness", "medical"],
        .other: ["other", "misc", "miscellaneous", "general", "uncategorized"],
    ])

    static let scopeTable: [String: Scope] = table([
        .work: ["work", "professional", "job", "career"],
        .personal: ["personal", "private", "life", "home"],
    ])

    private static func table<T>(_ rows: [T: [String]]) -> [String: T] {
        var out: [String: T] = [:]
        for (value, names) in rows { for name in names { out[name] = value } }
        return out
    }

    /// Lowercased; `_`, `-` and `/` become spaces; spaces collapse.
    static func normalize(_ value: String) -> String {
        let spaced = value.lowercased().map { $0 == "_" || $0 == "-" || $0 == "/" ? " " : $0 }
        return String(spaced).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// An exact match; failing that, the value without a trailing "s". Never a substring.
    static func lookup<T>(_ table: [String: T], _ raw: String?) -> T? {
        guard let raw else { return nil }
        let v = normalize(raw)
        if let hit = table[v] { return hit }
        if v.hasSuffix("s"), let hit = table[String(v.dropLast())] { return hit }
        return nil
    }

    static func category(_ raw: String?) -> Category? { lookup(categoryTable, raw) }
    static func basis(_ raw: String?) -> Basis? { lookup(basisTable, raw) }
    static func source(_ raw: String?) -> SourceKind? { lookup(sourceTable, raw) }
    static func scope(_ raw: String?) -> Scope? { lookup(scopeTable, raw) }

    /// `<…>` or "short phrase": the template's own wording, not a fact.
    static func isPlaceholder(_ value: String) -> Bool {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 2, t.hasPrefix("<"), t.hasSuffix(">") { return true }
        return t.lowercased() == "short phrase"
    }

    /// A value that means nothing in its own field but clearly belongs to another, empty one
    /// (`"type": "inferred"`) moves there.
    static func reassign(_ fact: inout RawFact) {
        for field in FactField.tagged {
            guard let value = fact[keyPath: field.path], !field.accepts(value) else { continue }
            for other in FactField.tagged where other != field && fact[keyPath: other.path] == nil && other.accepts(value) {
                fact[keyPath: other.path] = value
                fact[keyPath: field.path] = nil
                break
            }
        }
    }
}

import Foundation

// The "Sensitive" list: facts about health, money, where you live, how to reach you, the people close to you,
// beliefs and legal matters, gathered in one place with one way to ask each AI to forget them. Found by category
// and by words in the fact, on the phone. It leans toward listing: a fact listed that isn't sensitive costs a glance;
// one missed stays hidden in the map.

public enum SensitiveKind: String, CaseIterable, Sendable, Identifiable {
    case health, money, home, contact, people, beliefs, legal

    /// The one rule for what the app keeps out of text you copy elsewhere (the profile and the tidy-up prompt): a
    /// sensitive topic, or sensitive words under any topic.
    public static func isSensitive(_ fact: Fact) -> Bool {
        fact.category.isSensitive || !kinds(of: fact).isEmpty
    }

    public var id: String { rawValue }

    /// "Health", "Money", …
    public var title: String {
        switch self {
        case .health: return "Health"
        case .money: return "Money"
        case .home: return "Where you live"
        case .contact: return "How to reach you"
        case .people: return "People close to you"
        case .beliefs: return "Beliefs and identity"
        case .legal: return "Legal"
        }
    }

    /// SF Symbol for the section.
    public var symbol: String {
        switch self {
        case .health: return "cross.case"
        case .money: return "banknote"
        case .home: return "house"
        case .contact: return "envelope"
        case .people: return "person.2"
        case .beliefs: return "sparkles"
        case .legal: return "building.columns"
        }
    }

    /// Matched at the start of a word, case-insensitively. A leading "=" means the whole word only (a plural "s"
    /// allowed), so "=son" finds "sons" but not "songs". Kept short and plain on purpose.
    static let stems: [SensitiveKind: [String]] = [
        .health: ["health", "medical", "medic", "diagnos", "disab", "therap", "illness", "disease", "symptom", "injur",
                  "surgery", "hospital", "doctor", "prescri", "medication", "pregnan", "fertility", "depress", "anxiety",
                  "adhd", "autis", "cancer", "diabet", "allerg", "mental health", "ptsd", "va rating", "service-connected",
                  "weight loss", "=diet", "addict", "sober", "rehab"],
        .money: ["salary", "income", "=wage", "debt", "=loan", "mortgage", "bank account", "banking", "credit card", "=bonus",
                 "refund", "=rent", "net worth", "savings", "investment", "investing", "crypto", "=tax", "taxes", "=owe",
                 "owes", "=budget", "financial hardship", "bankrupt", "pension", "401k", "$", "£", "€"],
        .home: ["lives in", "live in", "lives at", "address", "apartment", "neighborhood", "neighbourhood", "=zip", "zip code",
                "postcode", "moved to", "moving to", "relocat", "hometown", "based in", "house in", "home in"],
        .contact: ["email address", "e-mail address", "phone number", "mobile number", "@", "username"],
        .people: ["wife", "wives", "husband", "spouse", "=partner", "girlfriend", "boyfriend", "fianc", "married", "marriage",
                  "divorc", "wedding", "honeymoon", "=son", "daughter", "=child", "children", "=kid", "baby", "babies",
                  "mother", "father", "=mom", "=dad", "parent", "sister", "brother", "family", "=friend", "colleague", "dating"],
        .beliefs: ["relig", "church", "faith", "christian", "muslim", "jewish", "hindu", "buddhis", "atheis", "politic",
                   "democrat", "republican", "=vote", "voted", "voting", "voter", "union member", "sexual", "=gay",
                   "lesbian", "bisexual", "transgender", "lgbt", "queer", "ethnic", "racial"],
        .legal: ["lawsuit", "=sue", "sued", "suing", "=court", "arrest", "convict", "criminal", "probation", "lawyer",
                 "attorney", "=legal", "=visa", "citizenship", "immigra", "police record", "=dui"],
    ]

    /// The kinds a fact's text and category suggest, in display order.
    public static func kinds(of fact: Fact) -> [SensitiveKind] {
        let text = " " + fact.text.lowercased() + " "
        var found = Set<SensitiveKind>()
        switch fact.category {
        case .health: found.insert(.health)
        case .people: found.insert(.people)
        case .values: found.insert(.beliefs)
        default: break
        }
        for (kind, stems) in stems where !found.contains(kind) {
            if stems.contains(where: { matches(text, $0) }) { found.insert(kind) }
        }
        return allCases.filter(found.contains)
    }

    /// A stem at the start of a word (or anywhere, for symbols); with "=", the whole word. `text` starts and ends
    /// with a space.
    static func matches(_ text: String, _ stem: String) -> Bool {
        let whole = stem.hasPrefix("=")
        let word = whole ? String(stem.dropFirst()) : stem
        guard let first = word.unicodeScalars.first, CharacterSet.letters.contains(first) else { return text.contains(word) }
        var search = text.startIndex
        while let range = text.range(of: word, range: search..<text.endIndex) {
            search = range.upperBound
            let before = text[text.index(before: range.lowerBound)]
            guard !before.isLetter && !before.isNumber else { continue }
            if !whole { return true }
            var end = range.upperBound
            if end < text.endIndex, text[end] == "s" { end = text.index(after: end) }
            if end == text.endIndex || !(text[end].isLetter || text[end].isNumber) { return true }
        }
        return false
    }
}

/// One section of the Sensitive list.
public struct SensitiveGroup: Sendable, Equatable, Identifiable {
    public var kind: SensitiveKind
    public var facts: [Fact]
    public var id: String { kind.rawValue }
}

extension Vault {
    /// Visible facts that look sensitive, grouped by kind. A fact goes in the first kind it matches.
    public func sensitiveGroups() -> [SensitiveGroup] {
        var groups: [SensitiveKind: [Fact]] = [:]
        for fact in visibleFacts {
            if let kind = SensitiveKind.kinds(of: fact).first { groups[kind, default: []].append(fact) }
        }
        return SensitiveKind.allCases.compactMap { kind in groups[kind].map { SensitiveGroup(kind: kind, facts: $0) } }
    }

    /// How many visible facts look sensitive.
    public var sensitiveCount: Int { sensitiveGroups().reduce(0) { $0 + $1.facts.count } }
}

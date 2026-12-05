import Foundation

/// A fact after validation and cleanup (section 6.3).
public struct CleanFact: Sendable, Equatable {
    public var text: String
    public var category: Category
    public var scope: Scope
    public var basis: Basis
    public var source: SourceKind

    public init(text: String, category: Category, scope: Scope, basis: Basis, source: SourceKind) {
        self.text = text; self.category = category; self.scope = scope; self.basis = basis; self.source = source
    }
}

/// A reply after validation and cleanup.
public struct CleanReply: Sendable, Equatable {
    public var aiName: String?
    public var memoryAccess: [SourceKind]
    public var complete: Bool
    public var facts: [CleanFact]
    /// Facts dropped because they looked like a password, key or account number.
    public var skippedSecrets: Int
    /// Facts ignored past the per-import cap.
    public var overCap: Int
    /// Facts dropped because the same fact came earlier in the same paste.
    public var mergedRepeats: Int = 0
    /// Template wording ("<short phrase>") dropped.
    public var droppedPlaceholders: Int = 0
    public var shape: ReplyShape = .json
    /// The reply also says the AI has no memory of the person.
    public var refusalNoted = false

    /// Only the first 2,000 facts are kept.
    public var capped: Bool { overCap > 0 }
}

public enum Cleanup {
    public static let maxFactsPerImport = 2000
    public static let maxTextLength = 200

    /// Validates and cleans a parsed reply (text cleanup v2, phase 2 section 6.2). Throws `.broken` for
    /// an unsupported format version and `.zeroFacts` when nothing usable is left.
    public static func clean(_ reply: ParsedReply) throws(ParseError) -> CleanReply {
        if let rmc = reply.rmc?.trimmingCharacters(in: .whitespaces), !rmc.isEmpty, !rmc.hasPrefix("0.") {
            throw .broken
        }
        var facts: [CleanFact] = []
        var seen = Set<String>()
        var skipped = 0, repeats = 0, placeholders = 0
        for raw in reply.facts {
            let untangled = untangle(raw.text ?? "")
            if FieldValues.isPlaceholder(untangled) { placeholders += 1; continue }
            guard let text = finish(untangled) else { continue }
            if looksSecret(text) { skipped += 1; continue }
            let key = Normalize.factKey(text)
            guard !key.isEmpty else { continue }
            guard seen.insert(key).inserted else { repeats += 1; continue }
            facts.append(CleanFact(
                text: text,
                category: FieldValues.category(raw.category) ?? .other,
                scope: FieldValues.scope(raw.scope) ?? .personal,
                basis: FieldValues.basis(raw.basis) ?? .inferred,
                source: FieldValues.source(raw.source) ?? .this_chat))
        }
        var overCap = 0
        if facts.count > maxFactsPerImport {
            overCap = facts.count - maxFactsPerImport
            facts = Array(facts.prefix(maxFactsPerImport))
        }
        if facts.isEmpty { throw .zeroFacts }
        var access: [SourceKind] = []
        for a in reply.memoryAccess.compactMap(FieldValues.source) where !access.contains(a) { access.append(a) }
        return CleanReply(aiName: reply.ai, memoryAccess: access, complete: reply.complete ?? true,
                          facts: facts, skippedSecrets: skipped, overCap: overCap, mergedRepeats: repeats,
                          droppedPlaceholders: placeholders, shape: reply.shape, refusalNoted: reply.refusalNoted)
    }

    /// Steps 1 to 4 and 6 of text cleanup. Nil when nothing is left.
    public static func cleanText(_ raw: String) -> String? { finish(untangle(raw)) }

    private static let wrappers: [(Character, Character)] = [("\"", "\""), ("\u{201C}", "\u{201D}"), ("'", "'"), ("\u{2018}", "\u{2019}")]
    private static let listMarker = try! NSRegularExpression(pattern: #"^(?:[-*•·–—]|\d{1,3}[.)])\s+"#)

    /// Collapses whitespace, strips quotes that wrap the whole text, and strips one leading list marker.
    static func untangle(_ raw: String) -> String {
        var s = collapse(raw)
        for (open, close) in wrappers where s.count >= 2 && s.first == open && s.last == close {
            let inner = s.dropFirst().dropLast()
            if !inner.contains(close) { s = collapse(String(inner)) }
            break
        }
        let ns = s as NSString
        if let m = listMarker.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
            s = ns.substring(from: m.range.upperBound)
        }
        return s
    }

    private static func collapse(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Removes a leading "User " or "The user ", capitalizes, and cuts to 200 characters.
    static func finish(_ text: String) -> String? {
        var s = text
        if ["user", "the user"].contains(s.lowercased()) { return nil }
        for prefix in ["the user ", "user "] where s.lowercased().hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count))
            break
        }
        s = s.trimmingCharacters(in: .whitespaces)
        guard let first = s.first else { return nil }
        s = first.uppercased() + s.dropFirst()
        if s.count > maxTextLength {
            s = String(s.prefix(maxTextLength)).trimmingCharacters(in: .whitespaces)
        }
        return s.isEmpty ? nil : s
    }

    private static let secretPatterns: [NSRegularExpression] = [
        "[0-9](?:[ -]?[0-9]){8,}",                  // 9+ digits, single spaces or dashes allowed between
        "(?i)password|passcode|api[ _-]?key",
        "sk-[A-Za-z0-9]{16,}",
        "AKIA[A-Z0-9]{16}",
        "ghp_[A-Za-z0-9]{20,}",
    ].map { try! NSRegularExpression(pattern: $0) }

    /// True when the text looks like it holds a password, key or account number.
    public static func looksSecret(_ text: String) -> Bool {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return secretPatterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }

    /// The paste as it's kept in the import record: every quoted string, and then every line, that
    /// looks like it holds a password, key or account number becomes "[removed]", so a skipped
    /// secret isn't kept in the vault or its backups.
    public static func redactSecrets(_ text: String) -> String {
        var s = text
        if let quoted = try? NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*""#) {
            let ns = s as NSString
            for match in quoted.matches(in: s, range: NSRange(location: 0, length: ns.length)).reversed() {
                let literal = ns.substring(with: match.range)
                if looksSecret(literal) {
                    s = (s as NSString).replacingCharacters(in: match.range, with: "\"[removed]\"")
                }
            }
        }
        return s.components(separatedBy: "\n").map { looksSecret($0) ? "[removed]" : $0 }.joined(separator: "\n")
    }

    /// "Skipped 1 item that looked like a password, key or account number." and the plural.
    public static func skippedNotice(_ count: Int) -> String? {
        switch count {
        case 0: return nil
        case 1: return "Skipped 1 item that looked like a password, key or account number."
        default: return "Skipped \(count) items that looked like passwords, keys or account numbers."
        }
    }
}

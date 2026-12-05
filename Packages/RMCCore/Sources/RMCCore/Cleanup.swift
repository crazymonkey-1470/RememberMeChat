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
}

public enum Cleanup {
    public static let maxFactsPerImport = 2000
    public static let maxTextLength = 200

    /// Validates and cleans a parsed reply. Throws `.broken` for an unsupported format version
    /// and `.zeroFacts` when nothing usable is left.
    public static func clean(_ reply: ParsedReply) throws(ParseError) -> CleanReply {
        if let rmc = reply.rmc?.trimmingCharacters(in: .whitespaces), !rmc.isEmpty, !rmc.hasPrefix("0.") {
            throw .broken
        }
        var facts: [CleanFact] = []
        var skipped = 0
        for raw in reply.facts {
            guard let text = cleanText(raw.text ?? "") else { continue }
            if looksSecret(text) { skipped += 1; continue }
            facts.append(CleanFact(
                text: text,
                category: Category(rawValue: lowered(raw.category)) ?? .other,
                scope: Scope(rawValue: lowered(raw.scope)) ?? .personal,
                basis: Basis(rawValue: lowered(raw.basis)) ?? .inferred,
                source: SourceKind(rawValue: lowered(raw.source)) ?? .this_chat))
        }
        var overCap = 0
        if facts.count > maxFactsPerImport {
            overCap = facts.count - maxFactsPerImport
            facts = Array(facts.prefix(maxFactsPerImport))
        }
        if facts.isEmpty { throw .zeroFacts }
        let access = reply.memoryAccess.compactMap { SourceKind(rawValue: lowered($0)) }
        var uniqueAccess: [SourceKind] = []
        for a in access where !uniqueAccess.contains(a) { uniqueAccess.append(a) }
        return CleanReply(aiName: reply.ai, memoryAccess: uniqueAccess, complete: reply.complete ?? true,
                          facts: facts, skippedSecrets: skipped, overCap: overCap)
    }

    private static func lowered(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Trims and collapses whitespace, removes a leading "User " or "The user ", capitalizes,
    /// and cuts to 200 characters. Nil when nothing is left.
    public static func cleanText(_ raw: String) -> String? {
        var s = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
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

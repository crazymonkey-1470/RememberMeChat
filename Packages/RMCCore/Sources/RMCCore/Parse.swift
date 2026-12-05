import Foundation

/// A minimal JSON value, decoded the same way on every platform.
public indirect enum JSONValue: Decodable, Sendable, Equatable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value") }
    }

    public var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "true" : "false"
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        case .string(let s):
            switch s.lowercased() { case "true", "yes": return true; case "false", "no": return false; default: return nil }
        default: return nil
        }
    }

    public var arrayValue: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    public var objectValue: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }

    public subscript(key: String) -> JSONValue? { objectValue?[key] }

    /// Parses JSON text; nil when it isn't valid JSON.
    public static func parse(_ text: String) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }
}

/// One fact as it appeared in a reply, before cleanup.
public struct RawFact: Sendable, Equatable {
    public var text: String?
    public var category: String?
    public var scope: String?
    public var basis: String?
    public var source: String?
}

/// Everything found in a pasted reply (all parts joined), before cleanup.
public struct ParsedReply: Sendable, Equatable {
    public var rmc: String?
    public var ai: String?
    public var memoryAccess: [String]
    public var complete: Bool?
    public var facts: [RawFact]
}

public enum ParseError: Error, Equatable, Sendable {
    /// No JSON found.
    case noJSON
    /// JSON still broken after repair (or not in the reply format).
    case broken
    /// The reply listed zero facts.
    case zeroFacts
}

public enum ReplyParser {
    /// Parses a paste: every fenced block (or the text from the first `{` to the last `}`),
    /// repairs curly quotes and trailing commas once if needed, and joins every reply that has a `facts` array.
    public static func parse(_ paste: String) throws(ParseError) -> ParsedReply {
        let candidates = self.candidates(in: paste)
        guard !candidates.isEmpty else { throw .noJSON }

        var kept: [[String: JSONValue]] = []
        for candidate in candidates {
            guard let value = JSONValue.parse(candidate) ?? JSONValue.parse(repair(candidate)) else { continue }
            if let object = value.objectValue, object["facts"]?.arrayValue != nil {
                kept.append(object)
            }
        }
        // Text that looked like JSON but never parsed, or parsed without a facts array.
        guard !kept.isEmpty else { throw .broken }

        var reply = ParsedReply(rmc: nil, ai: nil, memoryAccess: [], complete: nil, facts: [])
        for object in kept {
            if reply.rmc == nil { reply.rmc = object["rmc"]?.stringValue }
            if reply.ai == nil, let ai = object["ai"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !ai.isEmpty {
                reply.ai = ai
            }
            for access in object["memory_access"]?.arrayValue ?? [] {
                if let s = access.stringValue, !reply.memoryAccess.contains(s) { reply.memoryAccess.append(s) }
            }
            for item in object["facts"]?.arrayValue ?? [] {
                if let o = item.objectValue {
                    reply.facts.append(RawFact(text: o["text"]?.stringValue, category: o["category"]?.stringValue,
                                               scope: o["scope"]?.stringValue, basis: o["basis"]?.stringValue,
                                               source: o["source"]?.stringValue))
                } else if let s = item.stringValue {
                    reply.facts.append(RawFact(text: s, category: nil, scope: nil, basis: nil, source: nil))
                }
            }
        }
        // The last kept candidate decides completeness.
        reply.complete = kept.last?["complete"]?.boolValue
        if reply.facts.isEmpty { throw .zeroFacts }
        return reply
    }

    /// Every fenced block in order; if there are none, the text from the first `{` to the last `}`.
    static func candidates(in text: String) -> [String] {
        var blocks: [String] = []
        let pattern = "```[A-Za-z0-9_-]*[ \\t]*\\r?\\n?([\\s\\S]*?)```"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let body = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !body.isEmpty { blocks.append(body) }
            }
        }
        if !blocks.isEmpty { return blocks }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first < last else { return [] }
        return [String(text[first...last])]
    }

    /// Straightens curly quotes and removes trailing commas before `}` or `]`.
    static func repair(_ text: String) -> String {
        var s = text
        for (curly, straight) in [("\u{201C}", "\""), ("\u{201D}", "\""), ("\u{2018}", "'"), ("\u{2019}", "'")] {
            s = s.replacingOccurrences(of: curly, with: straight)
        }
        if let regex = try? NSRegularExpression(pattern: ",(\\s*[}\\]])") {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "$1")
        }
        return s
    }
}

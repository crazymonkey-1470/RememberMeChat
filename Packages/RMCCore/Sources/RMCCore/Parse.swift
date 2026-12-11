import Foundation

// MARK: - JSON values

/// A JSON object that keeps its keys in the order they were written, so facts grouped by category
/// flatten in the reply's own order on every platform.
public struct JSONObject: Sendable, Equatable, Sequence {
    public private(set) var keys: [String] = []
    public private(set) var values: [String: JSONValue] = [:]

    public init() {}

    /// From a dictionary (keys sorted, since a dictionary has no order).
    public init(_ dictionary: [String: JSONValue]) {
        keys = dictionary.keys.sorted()
        values = dictionary
    }

    public subscript(key: String) -> JSONValue? { values[key] }

    /// A repeated key keeps its first position and its last value (as JSONSerialization does).
    public mutating func set(_ key: String, _ value: JSONValue) {
        if values.updateValue(value, forKey: key) == nil { keys.append(key) }
    }

    public var count: Int { keys.count }

    public func makeIterator() -> AnyIterator<(key: String, value: JSONValue)> {
        var index = 0
        let keys = keys, values = values
        return AnyIterator {
            guard index < keys.count else { return nil }
            defer { index += 1 }
            return (keys[index], values[keys[index]]!)
        }
    }
}

/// A minimal JSON value, parsed the same way on every platform.
public indirect enum JSONValue: Decodable, Sendable, Equatable {
    case string(String), number(Double), bool(Bool), object(JSONObject), array([JSONValue]), null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(JSONObject(o)) }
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

    /// A boolean; the strings true/false/yes/no/1/0; the numbers 1/0.
    public var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        case .number(let n): return n == 1 ? true : n == 0 ? false : nil
        case .string(let s):
            switch s.trimmingCharacters(in: .whitespaces).lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }

    public var arrayValue: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    public var objectValue: JSONObject? { if case .object(let o) = self { return o }; return nil }

    public subscript(key: String) -> JSONValue? { objectValue?[key] }

    /// Parses JSON text (RFC 8259; any value at the top); nil when it isn't valid JSON.
    public static func parse(_ text: String) -> JSONValue? { JSONReader.parse(text) }
}

/// A strict JSON reader over UTF-8 bytes. Keeps object key order, and limits nesting so a hostile
/// paste can't overflow the stack.
struct JSONReader {
    private let bytes: [UInt8]
    private var i = 0
    private var depth = 0
    private static let maxDepth = 200

    private init(_ text: String) { bytes = Array(text.utf8) }

    static func parse(_ text: String) -> JSONValue? {
        var reader = JSONReader(text)
        reader.skipSpace()
        guard let value = reader.value() else { return nil }
        reader.skipSpace()
        return reader.i == reader.bytes.count ? value : nil
    }

    private mutating func skipSpace() {
        while i < bytes.count, bytes[i] == 0x20 || bytes[i] == 0x0A || bytes[i] == 0x0D || bytes[i] == 0x09 { i += 1 }
    }

    private func at(_ ascii: Unicode.Scalar) -> Bool { i < bytes.count && bytes[i] == UInt8(ascii: ascii) }

    private mutating func value() -> JSONValue? {
        guard i < bytes.count else { return nil }
        switch bytes[i] {
        case UInt8(ascii: "{"): return object()
        case UInt8(ascii: "["): return array()
        case UInt8(ascii: "\""): return string().map(JSONValue.string)
        case UInt8(ascii: "t"): return literal("true", .bool(true))
        case UInt8(ascii: "f"): return literal("false", .bool(false))
        case UInt8(ascii: "n"): return literal("null", .null)
        default: return number()
        }
    }

    private mutating func literal(_ word: String, _ result: JSONValue) -> JSONValue? {
        let w = word.utf8
        guard i + w.count <= bytes.count, bytes[i..<i + w.count].elementsEqual(w) else { return nil }
        i += w.count
        return result
    }

    private mutating func object() -> JSONValue? {
        depth += 1
        defer { depth -= 1 }
        guard depth <= Self.maxDepth else { return nil }
        i += 1
        var object = JSONObject()
        skipSpace()
        if at("}") { i += 1; return .object(object) }
        while true {
            skipSpace()
            guard at("\""), let key = string() else { return nil }
            skipSpace()
            guard at(":") else { return nil }
            i += 1
            skipSpace()
            guard let v = value() else { return nil }
            object.set(key, v)
            skipSpace()
            if at(",") { i += 1; continue }
            if at("}") { i += 1; return .object(object) }
            return nil
        }
    }

    private mutating func array() -> JSONValue? {
        depth += 1
        defer { depth -= 1 }
        guard depth <= Self.maxDepth else { return nil }
        i += 1
        var items: [JSONValue] = []
        skipSpace()
        if at("]") { i += 1; return .array(items) }
        while true {
            skipSpace()
            guard let v = value() else { return nil }
            items.append(v)
            skipSpace()
            if at(",") { i += 1; continue }
            if at("]") { i += 1; return .array(items) }
            return nil
        }
    }

    private mutating func string() -> String? {
        i += 1 // the opening quote
        var out: [UInt8] = []
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: "\"") { i += 1; return String(decoding: out, as: UTF8.self) }
            if b < 0x20 { return nil }
            if b != UInt8(ascii: "\\") { out.append(b); i += 1; continue }
            i += 1
            guard i < bytes.count else { return nil }
            let e = bytes[i]
            i += 1
            switch e {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): out.append(e)
            case UInt8(ascii: "b"): out.append(0x08)
            case UInt8(ascii: "f"): out.append(0x0C)
            case UInt8(ascii: "n"): out.append(0x0A)
            case UInt8(ascii: "r"): out.append(0x0D)
            case UInt8(ascii: "t"): out.append(0x09)
            case UInt8(ascii: "u"):
                guard var code = hex4() else { return nil }
                if (0xD800...0xDBFF).contains(code) {
                    guard at("\\"), i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "u") else { return nil }
                    i += 2
                    guard let low = hex4(), (0xDC00...0xDFFF).contains(low) else { return nil }
                    code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                }
                guard let scalar = Unicode.Scalar(code) else { return nil }
                out.append(contentsOf: Array(String(Character(scalar)).utf8))
            default: return nil
            }
        }
        return nil
    }

    private mutating func hex4() -> UInt32? {
        guard i + 4 <= bytes.count else { return nil }
        var v: UInt32 = 0
        for _ in 0..<4 {
            let b = bytes[i]
            let d: UInt32
            switch b {
            case 0x30...0x39: d = UInt32(b - 0x30)
            case 0x41...0x46: d = UInt32(b - 0x41 + 10)
            case 0x61...0x66: d = UInt32(b - 0x61 + 10)
            default: return nil
            }
            v = v * 16 + d
            i += 1
        }
        return v
    }

    private mutating func number() -> JSONValue? {
        func digits() -> Bool {
            let start = i
            while i < bytes.count, (0x30...0x39).contains(bytes[i]) { i += 1 }
            return i > start
        }
        let start = i
        if at("-") { i += 1 }
        guard i < bytes.count, (0x30...0x39).contains(bytes[i]) else { return nil }
        if bytes[i] == 0x30 { i += 1 } else { _ = digits() }
        if at(".") { i += 1; guard digits() else { return nil } }
        if at("e") || at("E") {
            i += 1
            if at("+") || at("-") { i += 1 }
            guard digits() else { return nil }
        }
        guard let n = Double(String(decoding: bytes[start..<i], as: UTF8.self)) else { return nil }
        return .number(n)
    }
}

// MARK: - Parsed replies

/// One fact as it appeared in a reply, before cleanup (fields already found by key synonym, values raw).
public struct RawFact: Sendable, Equatable {
    public var text: String?
    public var category: String?
    public var scope: String?
    public var basis: String?
    public var source: String?
    /// When the AI says it first learned it, as written ("2026-04", "unknown").
    public var since: String?
    /// How often it has come up, as written ("once", "a few times").
    public var mentions: String?

    public init(text: String?, category: String? = nil, scope: String? = nil, basis: String? = nil, source: String? = nil,
                since: String? = nil, mentions: String? = nil) {
        self.text = text; self.category = category; self.scope = scope; self.basis = basis; self.source = source
        self.since = since; self.mentions = mentions
    }
}

/// How the facts were found.
public enum ReplyShape: String, Sendable, Equatable {
    /// A JSON reply, in the usual format or one of the accepted variations, after any repairs.
    case json
    /// Fact objects salvaged one at a time from a cut-off or damaged reply.
    case salvaged
    /// No JSON: a bulleted or numbered list, or a table. The person reviews every item.
    case plainList
}

/// Everything found in a pasted reply (all parts joined), before cleanup.
public struct ParsedReply: Sendable, Equatable {
    public var rmc: String?
    public var ai: String?
    public var memoryAccess: [String]
    public var complete: Bool?
    public var facts: [RawFact]
    public var shape: ReplyShape = .json
    /// The reply also says the AI has no memory of the person (shown above a plain list).
    public var refusalNoted = false

    public init(rmc: String? = nil, ai: String? = nil, memoryAccess: [String] = [], complete: Bool? = nil,
                facts: [RawFact] = [], shape: ReplyShape = .json, refusalNoted: Bool = false) {
        self.rmc = rmc; self.ai = ai; self.memoryAccess = memoryAccess; self.complete = complete
        self.facts = facts; self.shape = shape; self.refusalNoted = refusalNoted
    }
}

public enum ParseError: Error, Equatable, Sendable {
    /// No JSON found.
    case noJSON
    /// JSON still broken after repair (or not in the reply format).
    case broken
    /// The reply listed zero facts.
    case zeroFacts
    /// The AI sent back the blank template instead of facts.
    case templateOnly
    /// Longer than `ReplyParser.maxBytes`: refused before it's read.
    case tooLong
    /// Replies from more than one AI in one paste (their names, in order). Joined, every fact would count as the first
    /// AI's, and a privacy request to that company could list another AI's facts (Codex audit, Dec 11).
    case mixedAIs([String])
}

/// What reading a paste found, before cleanup.
public enum ReadResult: Sendable, Equatable {
    case reply(ParsedReply)
    /// The AI says it has no memory of the person; `ai` is the name it gave, if any.
    case refusal(ai: String?)
    case failure(ParseError)
}

// MARK: - Reading a paste (phase 2, section 6.1)

public enum ReplyParser {
    /// Ten times the largest real reply in the test corpus (Fixtures/realworld/47-huge.txt, 386,476 bytes). A longer
    /// paste is refused before it's read, so a whole chat or a stray file can't stall the app.
    public static let maxBytes = 3_864_760

    /// What to say about a paste over the limit.
    public static func tooLongMessage(ai: String) -> String {
        "That paste is too long to be one reply (the limit is about 3.9 MB). Copy only the code block from \(ai), not the whole chat, and paste it here."
    }

    /// What to say about a paste with replies from more than one AI.
    public static func mixedMessage(_ names: [String]) -> String {
        "This paste has replies from \(RequestText.joinList(names)). Add one AI's reply at a time, so each AI only gets its own facts."
    }

    /// True when a paste is over `maxBytes` (counted in UTF-8 bytes, which a Swift string knows without reading it).
    public static func isTooLong(_ paste: String) -> Bool { paste.utf8.count > maxBytes }

    /// Reads a paste: normalize; parse each candidate with escalating repairs and detect its shape;
    /// salvage complete fact objects from a damaged reply; then try a plain list, then a refusal.
    public static func read(_ paste: String) -> ReadResult {
        guard !isTooLong(paste) else { return .failure(.tooLong) }
        let text = normalize(paste)
        let fenced = fencedBlocks(in: text)
        let spanned = spans(in: text)
        var sawFactsArray = false
        var sawTemplate = false
        var kept: [ParsedReply] = []

        func consider(_ candidates: [String]) {
            for candidate in candidates {
                guard let value = decode(candidate) else { continue }
                switch shape(of: value) {
                case .usable(let reply): kept.append(reply)
                case .template: sawTemplate = true
                case .noFacts: sawFactsArray = true
                case .notAReply: break
                }
            }
        }
        consider(fenced)
        if kept.isEmpty { consider(spanned) }
        if !kept.isEmpty {
            let names = distinctAIs(kept.compactMap(\.ai))
            if names.count > 1 { return .failure(.mixedAIs(names)) }
            return .reply(join(kept))
        }

        if let salvaged = salvage(text) {
            let names = distinctAIs(aiNames(in: text))
            if names.count > 1 { return .failure(.mixedAIs(names)) }
            return .reply(salvaged)
        }
        if sawTemplate { return .failure(.templateOnly) }

        let refused = isRefusal(text)
        if var list = plainList(in: text) {
            list.refusalNoted = refused
            return .reply(list)
        }
        if refused { return .refusal(ai: aiName(in: text)) }
        if sawFactsArray { return .failure(.zeroFacts) }
        return .failure(fenced.isEmpty && spanned.isEmpty ? .noJSON : .broken)
    }

    /// The reply, or the error a paste gives. A refusal counts as zero facts here; `read` tells them apart.
    public static func parse(_ paste: String) throws(ParseError) -> ParsedReply {
        switch read(paste) {
        case .reply(let reply): return reply
        case .refusal: throw .zeroFacts
        case .failure(let error): throw error
        }
    }

    // MARK: Stage 0: normalize

    /// Drops the byte-order mark and zero-width characters, turns every Unicode space separator into a
    /// plain space, and turns CRLF and CR into LF.
    static func normalize(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        var afterCR = false
        for scalar in text.unicodeScalars {
            if scalar == "\n", afterCR { afterCR = false; continue }
            afterCR = scalar == "\r"
            switch scalar {
            case "\u{FEFF}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}": continue
            case "\r": out.append("\n")
            default:
                out.append(scalar.properties.generalCategory == .spaceSeparator ? " " : scalar)
            }
        }
        return String(out)
    }

    // MARK: Stage 1: candidates

    private static let fence = try! NSRegularExpression(pattern: "(```|~~~)[ \\t]*[A-Za-z]*[ \\t]*\\n?([\\s\\S]*?)\\1")

    /// Every fenced block: three backticks or tildes, an optional language tag of letters, then the content
    /// up to the next fence of the same characters (it may start on the fence's own line).
    static func fencedBlocks(in text: String) -> [String] {
        let ns = text as NSString
        return fence.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let body = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            return body.isEmpty ? nil : body
        }
    }

    /// The span from the first `{` or `[` to the last `}` or `]`. Then, if it differs, the span from the
    /// first `{` to the last `}`, so a bracket in the chatter around a reply ("[1]") doesn't spoil it.
    static func spans(in text: String) -> [String] {
        let chars = Array(text.unicodeScalars)
        func span(_ open: (Unicode.Scalar) -> Bool, _ close: (Unicode.Scalar) -> Bool) -> String? {
            guard let first = chars.firstIndex(where: open), let last = chars.lastIndex(where: close), first < last else { return nil }
            var view = String.UnicodeScalarView()
            view.append(contentsOf: chars[first...last])
            return String(view)
        }
        var out: [String] = []
        if let mixed = span({ $0 == "{" || $0 == "[" }, { $0 == "}" || $0 == "]" }) { out.append(mixed) }
        if let curly = span({ $0 == "{" }, { $0 == "}" }), !out.contains(curly) { out.append(curly) }
        return out
    }

    /// For the merge reply: every fenced block, or else the spans.
    static func candidates(in text: String) -> [String] {
        let normalized = normalize(text)
        let fenced = fencedBlocks(in: normalized)
        return fenced.isEmpty ? spans(in: normalized) : fenced
    }

    // MARK: Stage 2: parse with escalating repairs

    /// Parses a candidate, stopping at the first attempt that works:
    /// 1. as it is;
    /// 2. the scanner alone (no quote straightening, so a fact can quote someone with curly quotes
    ///    inside straight ones);
    /// 3. repair A: curly quotes straightened, HTML entities unescaped, trailing commas dropped;
    /// 4. repair B: repair A plus the full scanner.
    /// A JSON string is unwrapped and read again. Failing everything, a candidate with `\"` is
    /// unescaped one level and read again (twice at most).
    static func decode(_ candidate: String, depth: Int = 0) -> JSONValue? {
        let attempts: [() -> String] = [
            { candidate },
            { scan(candidate, full: true) },
            { scan(repairA(candidate), full: false) },
            { scan(repairA(candidate), full: true) },
        ]
        for attempt in attempts {
            guard let value = JSONValue.parse(attempt()) else { continue }
            if case .string(let inner) = value {
                return depth < 2 ? decode(inner, depth: depth + 1) : nil
            }
            return value
        }
        if depth < 2, candidate.contains("\\\"") {
            return decode(unescapeOneLevel(candidate), depth: depth + 1)
        }
        return nil
    }

    /// Straightens curly quotes; unescapes HTML entities when the text has `&quot;`.
    static func repairA(_ text: String) -> String {
        var s = text
        for (curly, straight) in [("\u{201C}", "\""), ("\u{201D}", "\""), ("\u{2018}", "'"), ("\u{2019}", "'")] {
            s = s.replacingOccurrences(of: curly, with: straight)
        }
        if s.contains("&quot;") {
            for (entity, plain) in [("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&#39;", "'"), ("&amp;", "&")] {
                s = s.replacingOccurrences(of: entity, with: plain)
            }
        }
        return s
    }

    /// The full scanner over normalized text (leaves valid JSON as it is).
    static func tidy(_ text: String) -> String { scan(normalize(text), full: true) }

    /// `\"` becomes `"`, `\\` becomes `\`, `\n` a line break and `\t` a tab.
    static func unescapeOneLevel(_ text: String) -> String {
        var out = ""
        var it = text.makeIterator()
        while let c = it.next() {
            guard c == "\\" else { out.append(c); continue }
            guard let n = it.next() else { out.append(c); break }
            switch n {
            case "\"": out.append("\"")
            case "\\": out.append("\\")
            case "n": out.append("\n")
            case "t": out.append("\t")
            default: out.append(c); out.append(n)
            }
        }
        return out
    }

    /// A string-aware scanner (never a regex over raw text). Always drops trailing commas before `}` or
    /// `]`. With `full` it also: strips `//` and `/* */` comments outside strings, so URLs in strings
    /// survive; quotes unquoted object keys; turns `True`, `False` and `None` into JSON; turns
    /// single-quoted strings into JSON strings (handling `\'` and inner `"`); drops the backslash of
    /// `\_`, `\*` and any other escape JSON doesn't allow; and turns raw line breaks and tabs inside
    /// strings into spaces.
    static func scan(_ text: String, full: Bool) -> String {
        let c = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        out.reserveCapacity(c.count)
        var i = 0

        func isSpace(_ s: Unicode.Scalar) -> Bool { s == " " || s == "\n" || s == "\r" || s == "\t" }
        func isIdentStart(_ s: Unicode.Scalar) -> Bool { (s >= "a" && s <= "z") || (s >= "A" && s <= "Z") || s == "_" || s == "$" }
        func isIdent(_ s: Unicode.Scalar) -> Bool { isIdentStart(s) || (s >= "0" && s <= "9") || s == "-" }
        /// The index just past a comment that starts at j, or nil.
        func commentEnd(_ j: Int) -> Int? {
            guard full, j + 1 < c.count, c[j] == "/" else { return nil }
            if c[j + 1] == "/" {
                var k = j + 2
                while k < c.count, c[k] != "\n" { k += 1 }
                return k
            }
            if c[j + 1] == "*" {
                var k = j + 2
                while k + 1 < c.count, !(c[k] == "*" && c[k + 1] == "/") { k += 1 }
                return min(k + 2, c.count)
            }
            return nil
        }
        func nextSignificant(_ j: Int) -> Unicode.Scalar? {
            var k = j
            while k < c.count {
                if isSpace(c[k]) { k += 1; continue }
                if let end = commentEnd(k) { k = end; continue }
                return c[k]
            }
            return nil
        }
        /// Copies a string that opened with `quote` (already consumed) as a JSON string.
        func copyString(quote: Unicode.Scalar) {
            out.append("\"")
            while i < c.count {
                let s = c[i]
                if s == "\\" {
                    guard i + 1 < c.count else { i += 1; break }
                    let e = c[i + 1]
                    i += 2
                    switch e {
                    case "\"", "\\", "/", "b", "f", "n", "r", "t", "u": out.append("\\"); out.append(e)
                    case "'": out.append("'")
                    default:
                        if !full { out.append("\\") }
                        out.append(e)
                    }
                    continue
                }
                i += 1
                if s == quote { out.append("\""); return }
                if s == "\"" { out.append("\\"); out.append("\""); continue } // inside single quotes
                if full, s == "\n" || s == "\r" || s == "\t" { out.append(" "); continue }
                out.append(s)
            }
            out.append("\"")
        }

        while i < c.count {
            let s = c[i]
            if s == "\"" { i += 1; copyString(quote: "\""); continue }
            if full, s == "'" { i += 1; copyString(quote: "'"); continue }
            if let end = commentEnd(i) { i = end; continue }
            if s == ",", let next = nextSignificant(i + 1), next == "}" || next == "]" { i += 1; continue }
            if full, s == "\\", i + 1 < c.count, c[i + 1] == "_" || c[i + 1] == "*" { i += 1; continue }
            if full, isIdentStart(s) {
                var j = i
                var word = String.UnicodeScalarView()
                while j < c.count {
                    if isIdent(c[j]) { word.append(c[j]); j += 1; continue }
                    if c[j] == "\\", j + 1 < c.count, c[j + 1] == "_" { word.append("_"); j += 2; continue }
                    break
                }
                let name = String(word)
                switch name {
                case "True", "true": out.append(contentsOf: "true".unicodeScalars)
                case "False", "false": out.append(contentsOf: "false".unicodeScalars)
                case "None", "null": out.append(contentsOf: "null".unicodeScalars)
                default:
                    if nextSignificant(j) == ":" {
                        out.append("\""); out.append(contentsOf: name.unicodeScalars); out.append("\"")
                    } else {
                        out.append(contentsOf: name.unicodeScalars)
                    }
                }
                i = j
                continue
            }
            out.append(s)
            i += 1
        }
        return String(out)
    }

    // MARK: Stage 3: shape

    enum Shape: Equatable {
        case usable(ParsedReply)
        case template
        case noFacts
        case notAReply
    }

    static func shape(of value: JSONValue) -> Shape {
        switch value {
        case .object(let top):
            let fields = FieldKeys.normalized(top)
            if let facts = FieldKeys.lookup(fields, FieldKeys.facts) {
                return reply(headers: [fields], facts: facts)
            }
            for (_, inner) in top {
                guard case .object(let nested) = inner else { continue }
                let nestedFields = FieldKeys.normalized(nested)
                if let facts = FieldKeys.lookup(nestedFields, FieldKeys.facts) {
                    return reply(headers: [fields, nestedFields], facts: facts)
                }
            }
            return .notAReply
        case .array:
            let shape = reply(headers: [], facts: value, defaultComplete: true)
            if case .noFacts = shape { return .notAReply }
            return shape
        default:
            return .notAReply
        }
    }

    /// A reply from its header objects (outer first; the inner one wins) and its facts value.
    private static func reply(headers: [[String: JSONValue]], facts value: JSONValue, defaultComplete: Bool? = nil) -> Shape {
        var reply = ParsedReply(complete: defaultComplete)
        for fields in headers {
            if let rmc = fields["rmc"]?.stringValue { reply.rmc = rmc }
            if let ai = FieldKeys.lookup(fields, FieldKeys.ai)?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
               !ai.isEmpty, !FieldValues.isPlaceholder(ai) {
                reply.ai = ai
            }
            if let complete = fields["complete"]?.boolValue { reply.complete = complete }
            if let access = FieldKeys.lookup(fields, FieldKeys.memoryAccess) { reply.memoryAccess = memoryAccessList(access) }
        }
        reply.facts = rawFacts(from: value)
        let texts = reply.facts.compactMap { $0.text?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if texts.isEmpty { return .noFacts }
        if texts.allSatisfy(FieldValues.isPlaceholder) { return .template }
        return .usable(reply)
    }

    /// An array, or a string split on commas or semicolons.
    static func memoryAccessList(_ value: JSONValue) -> [String] {
        if let items = value.arrayValue { return items.compactMap(\.stringValue) }
        if let s = value.stringValue {
            return s.split(whereSeparator: { $0 == "," || $0 == ";" }).map { $0.trimmingCharacters(in: .whitespaces) }
        }
        return []
    }

    /// Facts from an array of objects or strings, or from an object of category → array.
    static func rawFacts(from value: JSONValue) -> [RawFact] {
        switch value {
        case .array(let items):
            return items.compactMap { rawFact(from: $0, category: nil) }
        case .object(let groups):
            var out: [RawFact] = []
            for (category, items) in groups {
                for item in items.arrayValue ?? [items] {
                    if let fact = rawFact(from: item, category: category) { out.append(fact) }
                }
            }
            return out
        default:
            return []
        }
    }

    /// One fact from an object (keys by synonym) or a string. A group's category applies unless the
    /// item has its own.
    static func rawFact(from value: JSONValue, category groupCategory: String?) -> RawFact? {
        if case .string(let text) = value { return RawFact(text: text, category: groupCategory) }
        guard let object = value.objectValue else { return nil }
        let fields = FieldKeys.normalized(object)
        var fact = RawFact(text: nil)
        // Canonical keys first, then synonyms. A synonym whose own field is taken goes to another
        // empty field its value fits ("type": "inferred" next to "category": "work").
        for field in FactField.allCases {
            if let v = fields[field.keys[0]]?.stringValue { fact[keyPath: field.path] = v }
        }
        for field in FactField.allCases {
            for key in field.keys.dropFirst() {
                guard let v = fields[key]?.stringValue else { continue }
                if fact[keyPath: field.path] == nil {
                    fact[keyPath: field.path] = v
                } else if let other = FactField.tagged.first(where: { $0 != field && fact[keyPath: $0.path] == nil && $0.accepts(v) }) {
                    fact[keyPath: other.path] = v
                }
            }
        }
        if fact.basis == nil {
            if fields["inferred"]?.boolValue == true { fact.basis = "inferred" }
            else if fields["stated"]?.boolValue == true || fields["explicit"]?.boolValue == true { fact.basis = "stated" }
        }
        if fact.category == nil { fact.category = groupCategory }
        FieldValues.reassign(&fact)
        return fact
    }

    /// The AIs that `names` mean, one name each, in order: "ChatGPT" and "chatgpt (GPT-5)" are one AI.
    static func distinctAIs(_ names: [String], registry: ServiceRegistry = .shared) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for name in names {
            let match = registry.match(name)
            if seen.insert(match.key).inserted { out.append(match.label) }
        }
        return out
    }

    /// Several replies (a cut-off reply and its "continue"): facts join in order, the last part decides
    /// completeness, and the first part that names its AI decides the AI.
    static func join(_ parts: [ParsedReply]) -> ParsedReply {
        var reply = ParsedReply()
        for part in parts {
            if reply.rmc == nil { reply.rmc = part.rmc }
            if reply.ai == nil { reply.ai = part.ai }
            for access in part.memoryAccess where !reply.memoryAccess.contains(access) { reply.memoryAccess.append(access) }
            reply.facts += part.facts
        }
        reply.complete = parts.last?.complete
        return reply
    }

    // MARK: Stage 4: salvage

    /// Every complete fact object in a damaged reply, left to right.
    static func salvage(_ text: String) -> ParsedReply? {
        let c = Array(text.unicodeScalars)
        var facts: [RawFact] = []
        var lastEnd = 0
        var i = 0
        while i < c.count {
            guard c[i] == "{", let end = matchingBrace(c, from: i) else { i += 1; continue }
            var view = String.UnicodeScalarView()
            view.append(contentsOf: c[i...end])
            if let object = decode(String(view))?.objectValue,
               FieldKeys.lookup(object, FieldKeys.text) != nil,
               let fact = rawFact(from: .object(object), category: nil),
               let t = fact.text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, !FieldValues.isPlaceholder(t) {
                facts.append(fact)
                lastEnd = end + 1
                i = end + 1
            } else {
                i += 1
            }
        }
        guard !facts.isEmpty else { return nil }
        var tail = String.UnicodeScalarView()
        tail.append(contentsOf: c[lastEnd...])
        let complete = firstMatch(#""complete"\s*:\s*"?(true|yes|1)\b"#, in: String(tail)) != nil
        return ParsedReply(ai: aiName(in: text), complete: complete, facts: facts, shape: .salvaged)
    }

    /// The `}` that closes the `{` at `start`, string-aware, looking at most 4,096 characters ahead.
    /// No single fact is that long, and the limit keeps salvage fast on long, broken pastes.
    static func matchingBrace(_ c: [Unicode.Scalar], from start: Int) -> Int? {
        var depth = 0
        var inString = false
        var escaped = false
        var k = start
        let limit = min(c.count, start + 4096)
        while k < limit {
            let s = c[k]
            if inString {
                if escaped { escaped = false } else if s == "\\" { escaped = true } else if s == "\"" { inString = false }
            } else if s == "\"" {
                inString = true
            } else if s == "{" {
                depth += 1
            } else if s == "}" {
                depth -= 1
                if depth == 0 { return k }
            }
            k += 1
        }
        return nil
    }

    static func aiName(in text: String) -> String? {
        guard let name = firstMatch(#""ai"\s*:\s*"([^"]+)""#, in: text, group: 1)?.trimmingCharacters(in: .whitespaces),
              !name.isEmpty, !FieldValues.isPlaceholder(name) else { return nil }
        return name
    }

    /// Every AI name a damaged paste gives, in order.
    static func aiNames(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #""ai"\s*:\s*"([^"]+)""#) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let name = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            return name.isEmpty || FieldValues.isPlaceholder(name) ? nil : name
        }
    }

    static func firstMatch(_ pattern: String, in text: String, group: Int = 0) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.range(at: group).location != NSNotFound else { return nil }
        return ns.substring(with: m.range(at: group))
    }

    // MARK: Stage 5: plain lists and refusals

    private static let bullet = try! NSRegularExpression(pattern: #"^\s*(?:[-*•·–—]|\d{1,3}[.)])\s+(.+?)\s*$"#)
    private static let headings = [
        #"^\s*#{1,6}\s+(.+?)\s*#*\s*:?\s*$"#,
        #"^\s*\*\*(.+?):?\*\*\s*:?\s*$"#,
        #"^\s*__(.+?):?__\s*:?\s*$"#,
        #"^\s*([\p{L}][\p{L} &/'’-]{0,60}):\s*$"#,
    ].map { try! NSRegularExpression(pattern: $0) }

    /// Two or more bullet or numbered lines, or a markdown table with a text-like column. A heading
    /// (`### Work`, `**Preferences**`, `Preferences:`) sets the category of the items after it.
    static func plainList(in text: String) -> ParsedReply? {
        let lines = text.components(separatedBy: "\n")
        if let table = table(in: lines) { return table }
        var facts: [RawFact] = []
        var category: String?
        for line in lines {
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let m = bullet.firstMatch(in: line, range: range) {
                facts.append(RawFact(text: ns.substring(with: m.range(at: 1)), category: category))
                continue
            }
            for heading in headings {
                guard let m = heading.firstMatch(in: line, range: range) else { continue }
                let name = ns.substring(with: m.range(at: 1))
                category = FieldValues.category(name) == nil ? nil : name
                break
            }
        }
        guard facts.count >= 2 else { return nil }
        return ParsedReply(complete: true, facts: facts, shape: .plainList)
    }

    /// A markdown table: a header row with a text-like column, a separator row, then one fact per row.
    static func table(in lines: [String]) -> ParsedReply? {
        func cells(_ line: String) -> [String]? {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("|"), t.count > 1 else { return nil }
            var parts = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.first == "" { parts.removeFirst() }
            if parts.last == "" { parts.removeLast() }
            return parts
        }
        func isSeparator(_ row: [String]) -> Bool {
            !row.isEmpty && row.allSatisfy { $0.range(of: #"^:?-{3,}:?$"#, options: .regularExpression) != nil }
        }
        var index = 0
        while index < lines.count {
            guard let header = cells(lines[index]), !isSeparator(header) else { index += 1; continue }
            let fields = header.map(FieldKeys.field(forHeader:))
            guard let textColumn = fields.firstIndex(of: .text) else { index += 1; continue }
            var facts: [RawFact] = []
            var j = index + 1
            while j < lines.count, let row = cells(lines[j]) {
                j += 1
                guard !isSeparator(row), textColumn < row.count, !row[textColumn].isEmpty else { continue }
                var fact = RawFact(text: nil)
                for (k, field) in fields.enumerated() {
                    guard let field, k < row.count, !row[k].isEmpty, fact[keyPath: field.path] == nil else { continue }
                    fact[keyPath: field.path] = row[k]
                }
                FieldValues.reassign(&fact)
                facts.append(fact)
            }
            if !facts.isEmpty { return ParsedReply(complete: true, facts: facts, shape: .plainList) }
            index = j
        }
        return nil
    }

    private static let refusalPatterns = [
        #"\b(don['’]?t|do not|can['’]?t|cannot|am not able to|['’]m not able to|am unable to|['’]m unable to)\s+(have|retain|store|keep|remember|recall|access|see)\b.{0,40}?\b(memor\w*|information|anything|details|previous|past|history|between (chats|conversations|sessions))"#,
        #"\bno (saved |stored |persistent )?memor(y|ies)\b"#,
        #"\beach (new )?(conversation|chat|session) (starts|is|begins) (fresh|new|from scratch)\b"#,
        #"\b(don['’]?t|do not) know anything about you\b"#,
    ].map { try! NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    /// True when the text says the AI has no memory of the person.
    static func isRefusal(_ text: String) -> Bool {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return refusalPatterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }
}

import Foundation

// "Tidy up duplicates" (M8): the merge prompt lists visible facts as "f1: text"; the AI groups IDs that mean
// the same thing; groups merge into the member with the most sources (ties: shortest text, then earliest).

public enum MergeError: Error, Equatable, Sendable {
    case noJSON, broken, tooLong

    public var message: String {
        switch self {
        case .noJSON: return "That doesn't look like the reply. Copy the whole code block and paste it here."
        case .broken: return "Part of the reply is missing or broken. Copy the whole code block again."
        case .tooLong: return ReplyParser.tooLongMessage(ai: "the AI")
        }
    }
}

/// The lines sent in the merge prompt and what each short ID points at.
public struct MergeList: Sendable, Equatable {
    public var lines: [String]
    /// "f1" → fact id
    public var ids: [String: String]
}

public struct MergeResult: Sendable, Equatable {
    /// Groups merged.
    public var groups: Int
    /// Facts folded into another fact.
    public var merged: Int
    /// Groups left alone because one member was graded "That's me" and another "Not me".
    public var skippedConflicts: Int
}

public enum MergeParser {
    /// Reads `{"rmc_merge":"0.1","groups":[["f1","f2"]]}` leniently: fences or chatter around it, curly quotes,
    /// trailing commas, numeric IDs, and IDs written without the "f".
    public static func groups(in text: String) throws(MergeError) -> [[String]] {
        guard !ReplyParser.isTooLong(text) else { throw .tooLong }
        let candidates = ReplyParser.candidates(in: text)
        if candidates.isEmpty { throw .noJSON }
        for candidate in candidates.reversed() {
            guard let value = ReplyParser.decode(candidate),
                  let object = value.objectValue, let groups = object["groups"]?.arrayValue else { continue }
            return groups.compactMap { group in
                let ids = (group.arrayValue ?? []).compactMap(normalizeId)
                return ids.isEmpty ? nil : ids
            }
        }
        throw .broken
    }

    static func normalizeId(_ value: JSONValue) -> String? {
        if case .bool = value { return nil }
        guard var raw = value.stringValue?.trimmingCharacters(in: .whitespaces).lowercased() else { return nil }
        if raw.hasPrefix("f") { raw.removeFirst() }
        guard let n = Int(raw), n > 0 else { return nil }
        return "f\(n)"
    }
}

extension Vault {
    /// One "f{n}: text" line per visible fact, in display order. The prompt goes to an AI of the person's choosing, so
    /// sensitive facts stay out of it, by the same rule as the profile (Codex audit, Dec 11). They are never merged.
    public func mergeList() -> MergeList {
        var lines: [String] = []
        var ids: [String: String] = [:]
        let shared = visibleFacts.filter { !SensitiveKind.isSensitive($0) }
        let ordered = Category.allCases.flatMap { category in shared.filter { $0.category == category } }
        for (i, fact) in ordered.enumerated() {
            let id = "f\(i + 1)"
            ids[id] = fact.id
            lines.append("\(id): \(fact.text)")
        }
        return MergeList(lines: lines, ids: ids)
    }

    /// Sensitive facts the tidy-up prompt leaves out.
    public var sensitiveLeftOutOfMerge: Int { visibleFacts.filter(SensitiveKind.isSensitive).count }

    /// Merges the groups in an AI's reply. Saves what it changed in `mergeUndo` (replacing any earlier undo), and which
    /// grades it copied onto a fact in `mergeAddedGrades`, so undo takes those away too.
    @discardableResult
    public mutating func applyMerge(reply: String, list: MergeList, now: Date) throws(MergeError) -> MergeResult {
        let groups = try MergeParser.groups(in: reply)
        var used = Set<String>()
        var undo: [String: Fact] = [:]
        var addedGrades: [String] = []
        var result = MergeResult(groups: 0, merged: 0, skippedConflicts: 0)
        for group in groups {
            var members: [Fact] = []
            for short in group {
                guard let id = list.ids[short], !used.contains(id), let fact = facts[id], !fact.deleted,
                      !members.contains(where: { $0.id == id }) else { continue }
                members.append(fact)
            }
            guard members.count >= 2 else { continue }
            let values = Set(members.compactMap { grades[$0.key]?.value })
            if values.count > 1 { result.skippedConflicts += 1; continue }

            let target = members.min { a, b in
                if a.sources.count != b.sources.count { return a.sources.count > b.sources.count }
                if a.text.count != b.text.count { return a.text.count < b.text.count }
                return a.order < b.order
            }!
            var merged = target
            for member in members where member.id != target.id {
                for source in member.sources where !merged.sources.contains(source) { merged.sources.append(source) }
                undo[member.id] = member
                facts[member.id] = nil
                result.merged += 1
            }
            if grades[target.key] == nil, let grade = members.compactMap({ grades[$0.key] }).first {
                grades[target.key] = grade
                addedGrades.append(target.key)
            }
            undo[target.id] = target
            facts[target.id] = merged
            used.formUnion(members.map(\.id))
            result.groups += 1
        }
        if result.groups > 0 {
            mergeUndo = undo
            mergeAddedGrades = addedGrades.isEmpty ? nil : addedGrades
            updatedAt = now
        }
        return result
    }

    /// Puts back every fact the last merge changed or removed, and takes away the grades it copied. Only offered until
    /// the next change to the facts (`dropMergeUndo`), so it never erases a later edit or grade.
    public mutating func undoMerge(now: Date) {
        guard let undo = mergeUndo else { return }
        for (id, fact) in undo { facts[id] = fact }
        for key in mergeAddedGrades ?? [] { grades[key] = nil }
        dropMergeUndo()
        updatedAt = now
    }

    /// Any later change to the facts or grades ends the chance to undo a merge (Codex audit, Dec 11).
    mutating func dropMergeUndo() {
        mergeUndo = nil
        mergeAddedGrades = nil
    }

    public var canUndoMerge: Bool { mergeUndo?.isEmpty == false }
}

import Foundation

/// A cleaned reply resolved to an AI, ready to apply to a vault.
/// One number on the map's summary tiles.
public struct SummaryStat: Sendable, Equatable {
    public var value: Int
    public var label: String
    public init(value: Int, label: String) { self.value = value; self.label = label }
}

public struct PreparedImport: Sendable, Equatable {
    public var aiKey: String
    public var aiLabel: String
    public var pickedKey: String
    public var pickedLabel: String
    public var reply: CleanReply
    /// Keys of the facts the person unticked on Review. Only the forget check reads them (an unticked fact is still
    /// in the reply); they're never saved.
    public var untickedKeys: Set<String> = []
    /// How the paste reached the app.
    public var origin: ImportOrigin = .asked

    /// True when the reply names a different AI from the one picked on screen.
    public var mismatch: Bool { aiKey != pickedKey }

    /// The one-line note shown when the reply names a different AI.
    public var mismatchNote: String? {
        mismatch ? "This reply says it's from \(aiLabel), not \(pickedLabel), so it was added as \(aiLabel)." : nil
    }
}

/// What applying an import will do for that AI.
public enum ImportPlan: Sendable, Equatable {
    /// The AI hasn't been imported yet.
    case new
    /// The AI's latest import is incomplete, so this paste continues it.
    case continuePart
    /// The AI's latest import is complete, so this replaces it (after the person confirms).
    case replace
}

/// A fact `delete` removed and the grade that went with it, for Undo.
public struct RemovedFact: Sendable, Equatable {
    public var fact: Fact
    public var grade: Grade?
}

public struct ImportResult: Sendable, Equatable {
    public var importId: String
    public var aiKey: String
    public var aiLabel: String
    /// Facts in this paste after cleanup.
    public var factCount: Int
    /// Facts that weren't in the vault before.
    public var newFacts: Int
    public var complete: Bool
    public var skippedSecrets: Int
    public var overCap: Int
    public var mismatchNote: String?
    public var plan: ImportPlan
    /// What this reply changed against the one it replaced; nil unless it replaced one.
    public var changes: ImportChanges? = nil
}

/// What reading a paste gave (phase 2, section 6.3).
public enum ImportOutcome: Sendable, Equatable {
    /// The usual format.
    case ok(PreparedImport)
    /// Salvaged from a cut-off or damaged reply.
    case partial(PreparedImport)
    /// No JSON; built from a list or table. The person reviews every item.
    case plainList(PreparedImport)
    /// The AI says it has no memory of the person.
    case refusal(aiKey: String, aiLabel: String)
    case failure(ParseError)

    public var prepared: PreparedImport? {
        switch self {
        case .ok(let p), .partial(let p), .plainList(let p): return p
        case .refusal, .failure: return nil
        }
    }
}

public enum Importer {
    /// Reads, cleans and resolves a paste. The reply's own `ai` wins over the AI picked on screen.
    public static func read(_ paste: String, pickedKey: String, pickedLabel: String,
                            registry: ServiceRegistry = .shared) -> ImportOutcome {
        let parsed: ParsedReply
        switch ReplyParser.read(paste) {
        case .failure(let error):
            return .failure(error)
        case .refusal(let name):
            let (key, label) = resolve(name, pickedKey: pickedKey, pickedLabel: pickedLabel, registry: registry)
            return .refusal(aiKey: key, aiLabel: label)
        case .reply(let reply):
            parsed = reply
        }
        let clean: CleanReply
        do {
            clean = try Cleanup.clean(parsed)
        } catch {
            // A JSON reply whose facts all went, next to refusal wording, is a refusal.
            if error == .zeroFacts, ReplyParser.isRefusal(ReplyParser.normalize(paste)) {
                let (key, label) = resolve(parsed.ai, pickedKey: pickedKey, pickedLabel: pickedLabel, registry: registry)
                return .refusal(aiKey: key, aiLabel: label)
            }
            return .failure(error)
        }
        let (key, label) = resolve(clean.aiName, pickedKey: pickedKey, pickedLabel: pickedLabel, registry: registry)
        let prepared = PreparedImport(aiKey: key, aiLabel: label, pickedKey: pickedKey, pickedLabel: pickedLabel,
                                      reply: clean)
        switch clean.shape {
        case .json: return .ok(prepared)
        case .salvaged: return .partial(prepared)
        case .plainList: return .plainList(prepared)
        }
    }

    /// `read`, throwing instead of returning a refusal or failure (a refusal throws `.zeroFacts`).
    public static func prepare(_ paste: String, pickedKey: String, pickedLabel: String,
                               registry: ServiceRegistry = .shared) throws(ParseError) -> PreparedImport {
        switch read(paste, pickedKey: pickedKey, pickedLabel: pickedLabel, registry: registry) {
        case .ok(let p), .partial(let p), .plainList(let p): return p
        case .refusal: throw .zeroFacts
        case .failure(let error): throw error
        }
    }

    /// The AI a name means. A name the registry doesn't know, while "Other" was picked, keeps the picked name.
    static func resolve(_ name: String?, pickedKey: String, pickedLabel: String,
                        registry: ServiceRegistry) -> (key: String, label: String) {
        guard let name else { return (pickedKey, pickedLabel) }
        let matched = registry.match(name)
        if matched.key.hasPrefix("other:") && pickedKey.hasPrefix("other:") { return (pickedKey, pickedLabel) }
        return (matched.key, matched.label)
    }

    /// The refusal message (exact wording from the brief).
    public static func refusalMessage(aiKey: String, aiLabel: String, registry: ServiceRegistry = .shared) -> String {
        let memory = registry.isKnown(aiKey) ? registry.info(for: aiKey).controls.memory : ""
        let place = memory.isEmpty ? "its settings" : memory
        return "\(aiLabel) says it doesn't have a memory of you. Turn on memory in \(aiLabel) (\(place)), or chat with it a little first, then try again."
    }

    /// The template-only message.
    public static func templateMessage(aiLabel: String) -> String {
        "\(aiLabel) sent back the blank template instead of facts. Paste the prompt again in a new chat."
    }
}

extension Vault {
    // MARK: Imports

    /// Distinct AI keys that have been imported, in import order.
    public var importedAIs: [String] {
        var seen = Set<String>()
        return imports.compactMap { seen.insert($0.aiKey).inserted ? $0.aiKey : nil }
    }

    public func latestImport(for aiKey: String) -> ImportRecord? {
        imports.last { $0.aiKey == aiKey }
    }

    /// The AI's latest import that reached the app this way.
    public func latestImport(for aiKey: String, origin: ImportOrigin) -> ImportRecord? {
        imports.last { $0.aiKey == aiKey && $0.origin == origin }
    }

    /// The label to show for an AI: its latest import's label, or the registry's.
    public func label(for aiKey: String, registry: ServiceRegistry = .shared) -> String {
        if registry.isKnown(aiKey) { return registry.label(for: aiKey) }
        return latestImport(for: aiKey)?.aiLabel ?? registry.label(for: aiKey)
    }

    public func company(for aiKey: String, registry: ServiceRegistry = .shared) -> String {
        registry.company(for: aiKey, label: label(for: aiKey, registry: registry))
    }

    /// Replies and settings pastes are planned apart: pasting an AI's settings never replaces its reply.
    public func importPlan(for aiKey: String, origin: ImportOrigin = .asked) -> ImportPlan {
        guard let latest = latestImport(for: aiKey, origin: origin) else { return .new }
        return latest.complete ? .replace : .continuePart
    }

    /// True when applying this import takes the place of what the AI told you before (confirm it with the person first).
    public func replaces(_ prepared: PreparedImport) -> Bool {
        Self.isWhole(prepared.reply, origin: prepared.origin) && importPlan(for: prepared.aiKey, origin: prepared.origin) == .replace
    }

    /// A reply that can take the place of an older one: `verifiable`. A settings paste is copied from the screen that
    /// lists every saved memory, so any whole one under the cap does.
    static func isWhole(_ reply: CleanReply, origin: ImportOrigin) -> Bool {
        origin == .settings ? reply.complete && !reply.capped : reply.verifiable
    }

    /// True when this complete import may be missing items, so the AI's older reply stays beside it.
    public func keepsOlder(_ prepared: PreparedImport) -> Bool {
        guard prepared.reply.complete, !Self.isWhole(prepared.reply, origin: prepared.origin) else { return false }
        switch importPlan(for: prepared.aiKey, origin: prepared.origin) {
        case .new: return false
        case .replace: return true
        case .continuePart: return imports.filter { $0.aiKey == prepared.aiKey && $0.origin == prepared.origin }.count > 1
        }
    }

    /// Applies a prepared import. When `replaces` is true, confirm with the person first.
    @discardableResult
    public mutating func apply(_ prepared: PreparedImport, now: Date, importId: String? = nil) -> ImportResult {
        let key = prepared.aiKey
        let origin = prepared.origin
        let plan = importPlan(for: key, origin: origin)
        let reply = prepared.reply
        dropMergeUndo()
        let recordId: String
        switch plan {
        case .continuePart:
            let index = imports.lastIndex { $0.aiKey == key && $0.origin == origin }!
            for access in reply.memoryAccess where !imports[index].memoryAccess.contains(access) {
                imports[index].memoryAccess.append(access)
            }
            imports[index].complete = reply.complete
            recordId = imports[index].id
        case .replace, .new:
            recordId = importId ?? Vault.newId(prefix: "i_")
            // A replacement in parts sits beside the reply it replaces until its last part arrives: nothing is removed
            // on part 1.
            imports.append(ImportRecord(id: recordId, aiKey: key, aiLabel: prepared.aiLabel, importedAt: now,
                                        memoryAccess: reply.memoryAccess, complete: reply.complete, origin: origin))
        }
        // What the replies this one replaces reported, for "what changed" (taken before their sources go).
        let older = Set(imports.filter { $0.aiKey == key && $0.origin == origin && $0.id != recordId }.map(\.id))
        let whole = Self.isWhole(reply, origin: origin)
        let before = origin == .asked && whole ? snapshot(of: older) : nil
        // A complete reply replaces the one before it now. A reply in parts does that when its last part arrives.
        // A reply that may be missing items (over the cap, rebuilt from damage, or a plain list) is added beside the
        // older one instead, so nothing it left out is taken away or counted as dropped.
        var swapped = whole && plan == .replace && swapIn(recordId, aiKey: key, origin: origin)

        var newFacts = 0
        for clean in reply.facts {
            let factKey = Normalize.factKey(clean.text)
            guard !factKey.isEmpty else { continue }
            let id = Normalize.factId(forKey: factKey)
            let source = FactSource(importId: recordId, aiKey: key, basis: clean.basis, source: clean.source, originalText: clean.text,
                                    since: clean.since.flatMap { $0.isAfter(now) ? nil : $0 }, mentions: clean.mentions)
            // A settings screen words things its own way: a line that says the same as a fact this AI
            // already reported joins that fact, so it isn't counted twice or as "not shown in settings".
            if origin == .settings, facts[id]?.key != factKey,
               let match = closestReported(to: clean.text, by: key, excluding: recordId) {
                if !facts[match.id]!.sources.contains(where: { $0.importId == recordId }) { facts[match.id]!.sources.append(source) }
                continue
            }
            if var fact = facts[id], fact.key == factKey {
                if !fact.sources.contains(where: { $0.importId == recordId }) { fact.sources.append(source) }
                if fact.deleted && !isWrong(factKey) { fact.deleted = false }
                fact.keptByYou = false
                facts[id] = fact
            } else if facts[id] == nil {
                facts[id] = Fact(id: id, key: factKey, text: clean.text, category: clean.category, scope: clean.scope,
                                 order: nextOrder, sources: [source], createdAt: now)
                nextOrder += 1
                newFacts += 1
            }
        }

        if whole && plan == .continuePart { swapped = swapIn(recordId, aiKey: key, origin: origin) }
        if swapped, let before {
            recordChanges(importId: recordId, before: before, aiKey: key, now: now, alsoReported: prepared.untickedKeys)
        }
        if swapped { pruneOrphans() }
        if reply.verifiable && origin == .asked { recordHistory(importId: recordId, aiKey: key, now: now) }
        // Only a reply to the prompt re-checks a forget request; the settings screen is a different view. A reply
        // that may be missing items can't show that something is gone.
        if reply.verifiable && origin == .asked {
            updateForgetStatuses(aiKey: key, importId: recordId, alsoReported: prepared.untickedKeys)
        }
        updatedAt = now
        return ImportResult(importId: recordId, aiKey: key, aiLabel: label(for: key), factCount: reply.facts.count,
                            newFacts: newFacts, complete: reply.complete, skippedSecrets: reply.skippedSecrets,
                            overCap: reply.overCap, mismatchNote: prepared.mismatchNote, plan: plan,
                            changes: swapped && origin == .asked ? changes?[key] : nil)
    }

    /// Parses, cleans and applies a paste in one step (re-imports are applied without asking).
    @discardableResult
    public mutating func importReply(_ paste: String, pickedKey: String, pickedLabel: String? = nil, now: Date,
                                     registry: ServiceRegistry = .shared) throws(ParseError) -> ImportResult {
        let label = pickedLabel ?? registry.label(for: pickedKey)
        let prepared = try Importer.prepare(paste, pickedKey: pickedKey, pickedLabel: label, registry: registry)
        return apply(prepared, now: now)
    }

    /// Puts a complete import in the place of this AI's earlier ones of the same origin, and takes their facts' sources
    /// away. Returns false when there was nothing to replace.
    mutating func swapIn(_ importId: String, aiKey: String, origin: ImportOrigin) -> Bool {
        let older = Set(imports.filter { $0.aiKey == aiKey && $0.origin == origin && $0.id != importId }.map(\.id))
        guard !older.isEmpty, let current = imports.firstIndex(where: { $0.id == importId }),
              let first = imports.firstIndex(where: { older.contains($0.id) }) else { return false }
        let record = imports.remove(at: current)
        imports.removeAll { older.contains($0.id) }
        imports.insert(record, at: min(first, imports.count))
        for id in facts.keys { facts[id]!.sources.removeAll { older.contains($0.importId) } }
        return true
    }

    /// Facts left with no sources stay (as "Kept by you") when graded yes or edited; the rest are removed.
    mutating func pruneOrphans() {
        for (id, fact) in facts where fact.sources.isEmpty {
            if isRight(fact.key) || fact.edited {
                facts[id]!.keptByYou = true
            } else {
                facts.removeValue(forKey: id)
            }
        }
    }

    /// When an AI's reply is complete, every forget ask to that AI is checked against everything in the reply: what was
    /// added and what the person unticked (`alsoReported`). Gone means "not reported"; back after that, "came back".
    /// A fact reworded in the new reply ("Has a dog called Rex" for "Has a dog named Rex") still counts as reported,
    /// so the app never says an AI forgot something it only said differently.
    mutating func updateForgetStatuses(aiKey: String, importId: String, alsoReported: Set<String> = []) {
        let inReply = facts.values.filter { $0.sources.contains { $0.importId == importId } }
        let present = Set(inReply.map(\.key)).union(alsoReported)
        let texts = inReply.map(\.text) + Array(alsoReported)
        for (factKey, request) in forgetRequests {
            var changed = request
            let reported = present.contains(factKey) || texts.contains { FactMatch.matches($0, request.text) }
            for i in changed.asks.indices where changed.asks[i].aiKey == aiKey {
                switch changed.asks[i].status {
                case .asked, .stillReported: changed.asks[i].status = reported ? .stillReported : .notReported
                case .notReported, .cameBack: changed.asks[i].status = reported ? .cameBack : .notReported
                }
            }
            forgetRequests[factKey] = changed
        }
    }

    static func newId(prefix: String) -> String {
        prefix + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12)
    }

    // MARK: Display state and visibility

    public func displayState(of fact: Fact) -> DisplayState {
        if let grade = grades[fact.key] { return grade.value.isWrong ? .rejected : .confirmed }
        return fact.allInferred ? .guessed : .told
    }

    /// Not deleted and not rejected.
    public func isVisible(_ fact: Fact) -> Bool {
        !fact.deleted && !isWrong(fact.key)
    }

    /// Graded wrong or out of date.
    public func isWrong(_ factKey: String) -> Bool { grades[factKey]?.value.isWrong ?? false }

    /// Graded right, or right but never told.
    public func isRight(_ factKey: String) -> Bool { grades[factKey]?.value.isRight ?? false }

    /// The fact this AI already reported (outside `importId`) that best says the same as `text`, if any.
    func closestReported(to text: String, by aiKey: String, excluding importId: String) -> Fact? {
        var best: (fact: Fact, score: Double)?
        for fact in facts.values where !fact.deleted
            && fact.sources.contains(where: { $0.aiKey == aiKey && $0.importId != importId }) {
            let score = FactMatch.score(text, fact.text)
            if score >= FactMatch.threshold, score > (best?.score ?? 0) || (score == best?.score && fact.order < best!.fact.order) {
                best = (fact, score)
            }
        }
        return best?.fact
    }

    /// Visible facts in import order.
    public var visibleFacts: [Fact] {
        facts.values.filter(isVisible).sorted { $0.order < $1.order }
    }

    public func fact(withKey key: String) -> Fact? {
        facts[Normalize.factId(forKey: key)].flatMap { $0.key == key ? $0 : nil }
    }

    /// AI keys that report a fact, in import order.
    public func aiKeys(of fact: Fact) -> [String] {
        let keys = Set(fact.sources.map(\.aiKey))
        let ordered = importedAIs.filter { keys.contains($0) }
        return ordered + fact.aiKeys.filter { !ordered.contains($0) }
    }

    /// "ChatGPT · Claude"
    public func aiNames(of fact: Fact, registry: ServiceRegistry = .shared) -> String {
        aiKeys(of: fact).map { label(for: $0, registry: registry) }.joined(separator: " · ")
    }

    /// Facts (not deleted) that an AI reported, in import order, including rejected ones.
    public func facts(reportedBy aiKey: String) -> [Fact] {
        facts.values.filter { !$0.deleted && $0.isReported(by: aiKey) }.sorted { $0.order < $1.order }
    }

    /// The fact in this AI's own words, as it reported them: not the person's edit, and not another AI's wording after
    /// a merge. A request to that AI's company quotes this (Codex audit, Dec 11).
    public func reportedText(of fact: Fact, by aiKey: String) -> String {
        fact.sources.first { $0.aiKey == aiKey }?.originalText ?? fact.text
    }

    // MARK: Summary lines

    /// "13 facts from 3 AIs", or "Claude knows 6 of 13 facts" when filtered. The map no longer counts facts in
    /// common: AIs word the same thing differently, so it read 1 for most people (Andrew, Dec 11).
    public func summaryLine(filter aiKey: String? = nil, registry: ServiceRegistry = .shared) -> String {
        let visible = visibleFacts
        let n = visible.count
        if let aiKey {
            let m = visible.filter { $0.isReported(by: aiKey) }.count
            return "\(label(for: aiKey, registry: registry)) knows \(m) of \(n) \(n == 1 ? "fact" : "facts")"
        }
        let k = importedAIs.count
        return "\(n) \(n == 1 ? "fact" : "facts") from \(k) \(k == 1 ? "AI" : "AIs")"
    }

    /// The summary line's numbers, for the map's stat tiles: facts and AIs or, with a filter, how many that AI knows
    /// out of all of them. VoiceOver still reads `summaryLine`.
    public func summaryStats(filter aiKey: String? = nil, registry: ServiceRegistry = .shared) -> [SummaryStat] {
        let visible = visibleFacts
        let n = visible.count
        if let aiKey {
            let m = visible.filter { $0.isReported(by: aiKey) }.count
            return [SummaryStat(value: m, label: "known by \(label(for: aiKey, registry: registry))"),
                    SummaryStat(value: n, label: n == 1 ? "fact in all" : "facts in all")]
        }
        let k = importedAIs.count
        return [SummaryStat(value: n, label: n == 1 ? "fact" : "facts"), SummaryStat(value: k, label: k == 1 ? "AI" : "AIs")]
    }

    // MARK: Grades and edits

    /// Sets or clears (nil) a fact's grade.
    public mutating func grade(factId: String, _ value: GradeValue?, now: Date) {
        guard let fact = facts[factId] else { return }
        if let value { grades[fact.key] = Grade(value: value, at: now) } else { grades.removeValue(forKey: fact.key) }
        dropMergeUndo()
        updatedAt = now
    }

    public mutating func setGrade(key: String, _ grade: Grade?, now: Date) {
        grades[key] = grade
        dropMergeUndo()
        updatedAt = now
    }

    public mutating func edit(factId: String, text: String, now: Date) {
        let trimmed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !trimmed.isEmpty, facts[factId] != nil else { return }
        facts[factId]!.text = String(trimmed.prefix(Cleanup.maxTextLength))
        facts[factId]!.edited = true
        dropMergeUndo()
        updatedAt = now
    }

    public mutating func move(factId: String, to category: Category, now: Date) {
        guard facts[factId] != nil else { return }
        facts[factId]!.category = category
        dropMergeUndo()
        updatedAt = now
    }

    /// Removes a fact from the app: its text, every AI's wording of it and its grade go from the saved file and from
    /// later backups. Only a "wrong" or "out of date" mark stays, under the fact's key, so the fact stays hidden if an AI
    /// reports it again. It used to be hidden and kept (Codex audit, Dec 11). Returns what went, for Undo; keep that
    /// in memory only.
    @discardableResult
    public mutating func delete(factId: String, now: Date) -> RemovedFact? {
        guard let fact = facts.removeValue(forKey: factId) else { return nil }
        var grade: Grade?
        if let g = grades[fact.key], !g.value.isWrong { grade = g; grades[fact.key] = nil }
        dropMergeUndo()
        updatedAt = now
        return RemovedFact(fact: fact, grade: grade)
    }

    /// Puts back a fact `delete` removed, unless a new reply has brought it back already.
    public mutating func undoDelete(_ removed: RemovedFact, now: Date) {
        guard facts[removed.fact.id] == nil else { return }
        facts[removed.fact.id] = removed.fact
        if let grade = removed.grade, grades[removed.fact.key] == nil { grades[removed.fact.key] = grade }
        dropMergeUndo()
        updatedAt = now
    }

    /// Removes facts an older version only hid when they were deleted. Returns how many went.
    @discardableResult
    public mutating func purgeDeleted() -> Int {
        let hidden = facts.values.filter(\.deleted)
        for fact in hidden {
            facts[fact.id] = nil
            if grades[fact.key]?.value.isWrong == false { grades[fact.key] = nil }
        }
        if mergeUndo?.values.contains(where: \.deleted) == true { dropMergeUndo() }
        return hidden.count
    }

    // MARK: Map groups

    /// Every topic with something in it, in the usual order, none folded into "More": the profile's list, where each
    /// topic folds open on its own.
    public func topicGroups(facts subset: [Fact]? = nil) -> [MapGroup] {
        let visible = subset ?? visibleFacts
        return Category.allCases.compactMap { category in
            let list = visible.filter { $0.category == category }
            return list.isEmpty ? nil : MapGroup(id: category.rawValue, title: category.title, categories: [category], facts: list)
        }
    }

    /// Pills for the map: topics with at least one visible fact, in display order. "Sensitive Info" takes Projects'
    /// place and holds every fact the Sensitive things page lists, out of its usual topic; project facts show under
    /// Work (Andrew, Dec 12: the map only, so the profile's list and All facts keep every topic). With more than 8,
    /// the 7 largest plus "More" (which holds the rest). `subset` limits the map to some of the visible facts (the map
    /// as of a month on the timeline).
    public func mapGroups(facts subset: [Fact]? = nil) -> [MapGroup] {
        let visible = subset ?? visibleFacts
        let sensitive = visible.filter(SensitiveKind.isSensitive)
        let others = visible.filter { !SensitiveKind.isSensitive($0) }
        var groups: [MapGroup] = []
        for category in Category.allCases {
            let members: [Category]
            switch category {
            case .projects:
                if !sensitive.isEmpty {
                    let categories = Category.allCases.filter { c in sensitive.contains { $0.category == c } }
                    groups.append(MapGroup(id: MapGroup.sensitiveId, title: MapGroup.sensitiveTitle, categories: categories, facts: sensitive))
                }
                continue
            case .work: members = [.work, .projects]
            default: members = [category]
            }
            let list = others.filter { members.contains($0.category) }
            guard !list.isEmpty else { continue }
            groups.append(MapGroup(id: category.rawValue, title: category.title,
                                   categories: members.filter { c in list.contains { $0.category == c } }, facts: list))
        }
        guard groups.count > 8 else { return groups }
        let largest = Set(groups.enumerated()
            .sorted { $0.element.facts.count != $1.element.facts.count ? $0.element.facts.count > $1.element.facts.count : $0.offset < $1.offset }
            .prefix(7).map(\.element.id))
        let rest = groups.filter { !largest.contains($0.id) }
        groups = groups.filter { largest.contains($0.id) }
        groups.append(MapGroup(id: "more", title: "More", categories: rest.flatMap(\.categories), facts: rest.flatMap(\.facts)))
        return groups
    }

    // MARK: Forget

    /// Records an "asked" forget request for each fact and AI. Asking again resets the status to asked.
    public mutating func askToForget(aiKey: String, factIds: [String], now: Date) {
        for id in factIds {
            guard let fact = facts[id] else { continue }
            var request = forgetRequests[fact.key] ?? ForgetRequest(text: fact.text, asks: [])
            request.text = fact.text
            if let index = request.asks.firstIndex(where: { $0.aiKey == aiKey }) {
                request.asks[index].status = .asked
                request.asks[index].at = now
            } else {
                request.asks.append(ForgetAsk(aiKey: aiKey, at: now))
            }
            forgetRequests[fact.key] = request
        }
        updatedAt = now
    }

    public func forgetStatus(factKey: String, aiKey: String) -> ForgetStatus? {
        forgetRequests[factKey]?.asks.first { $0.aiKey == aiKey }?.status
    }

    /// Ticks or unticks a cleanup step for every forget request to this AI.
    public mutating func setForgetChecklist(aiKey: String, step: String, ticked: Bool, now: Date) {
        for (key, request) in forgetRequests {
            var changed = request
            for i in changed.asks.indices where changed.asks[i].aiKey == aiKey { changed.asks[i].checklist[step] = ticked }
            forgetRequests[key] = changed
        }
        updatedAt = now
    }

    /// Whether a cleanup step is ticked for this AI (on its most recent ask).
    public func forgetChecklist(aiKey: String, step: String) -> Bool {
        let asks = forgetRequests.values.flatMap(\.asks).filter { $0.aiKey == aiKey }
        return asks.max { $0.at < $1.at }?.checklist[step] ?? false
    }

    /// Every forget request, newest first, including facts no AI reports anymore.
    public func forgetList() -> [ForgetListEntry] {
        forgetRequests.map { key, request in
            ForgetListEntry(key: key, text: request.text, asks: request.asks, factId: fact(withKey: key)?.id)
        }.sorted {
            let a = $0.asks.map(\.at).max() ?? .distantPast, b = $1.asks.map(\.at).max() ?? .distantPast
            return a != b ? a > b : $0.text < $1.text
        }
    }

    /// Number of facts each AI still reports (or reports again) after being asked to forget them.
    public func stillReportedCounts() -> [(aiKey: String, count: Int)] {
        var counts: [String: Int] = [:]
        for request in forgetRequests.values {
            for ask in request.asks where ask.status.isReported { counts[ask.aiKey, default: 0] += 1 }
        }
        let order = importedAIs + counts.keys.sorted()
        var seen = Set<String>()
        return order.compactMap { key in
            guard seen.insert(key).inserted, let c = counts[key], c > 0 else { return nil }
            return (key, c)
        }
    }
}

public struct MapGroup: Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var categories: [Category]
    public var facts: [Fact]

    /// The map's group of sensitive facts (Dec 12).
    public static let sensitiveId = "sensitive"
    public static let sensitiveTitle = "Sensitive Info"
}

public struct ForgetListEntry: Sendable, Equatable, Identifiable {
    public var key: String
    public var text: String
    public var asks: [ForgetAsk]
    /// Nil when the fact is no longer in the vault (no AI reports it and it wasn't kept).
    public var factId: String?
    public var id: String { key }
}

public enum ForgetText {
    /// "Asked", "No longer reported by {AI}", "Still reported by {AI}", "Came back: reported again by {AI}".
    public static func status(_ status: ForgetStatus, ai: String) -> String {
        switch status {
        case .asked: return "Asked"
        case .notReported: return "No longer reported by \(ai)"
        case .stillReported: return "Still reported by \(ai)"
        case .cameBack: return "Came back: reported again by \(ai)"
        }
    }
}

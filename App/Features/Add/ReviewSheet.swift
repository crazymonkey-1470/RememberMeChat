import SwiftUI
import RMCCore

/// How a reply was read, for the review screen's banners.
enum ReviewKind: Equatable {
    case usual, partial, plainList
}

struct ReviewItem: Identifiable {
    let id = UUID()
    var kind: ReviewKind
    var prepared: PreparedImport

    init?(_ outcome: ImportOutcome) {
        switch outcome {
        case .ok(let p): kind = .usual; prepared = p
        case .partial(let p): kind = .partial; prepared = p
        case .plainList(let p): kind = .plainList; prepared = p
        case .refusal, .failure: return nil
        }
    }
}

/// "Review before adding" (phase 2, 6.3): between pasting and importing. Every real import uses it.
struct ReviewSheet: View {
    @Environment(AppModel.self) private var model
    let item: ReviewItem
    var onAdd: (PreparedImport) -> Void
    var onCancel: () -> Void
    @State private var unticked: Set<Int> = []
    @State private var categories: [Int: FactCategory] = [:]
    @State private var pendingReplace: PreparedImport?

    private var reply: CleanReply { item.prepared.reply }
    private var ai: String { item.prepared.aiLabel }
    private var keptCount: Int { reply.facts.count - unticked.count }

    /// "7 facts from ChatGPT".
    var summary: String { Self.summary(item) }
    var notes: [String] { Self.notes(reply) }
    var banners: [String] { Self.banners(item, registry: model.registry, keepsOlder: model.vault.keepsOlder(item.prepared)) }

    static func summary(_ item: ReviewItem) -> String {
        let n = item.prepared.reply.facts.count
        return "\(n) \(n == 1 ? "fact" : "facts") from \(item.prepared.aiLabel)"
    }

    /// The skipped, merged and capped notes, in that order.
    static func notes(_ reply: CleanReply) -> [String] {
        var out: [String] = []
        if let skipped = Cleanup.skippedNotice(reply.skippedSecrets) { out.append(skipped) }
        if reply.mergedRepeats > 0 { out.append("Merged \(reply.mergedRepeats) \(reply.mergedRepeats == 1 ? "repeat" : "repeats")") }
        if reply.capped { out.append("Showing the first 2,000") }
        return out
    }

    /// `keepsOlder`: this reply may be missing items, so it goes beside the AI's older reply instead of replacing it.
    static func banners(_ item: ReviewItem, registry: ServiceRegistry, keepsOlder: Bool = false) -> [String] {
        let reply = item.prepared.reply
        let ai = item.prepared.aiLabel
        var out: [String] = []
        if let note = item.prepared.mismatchNote { out.append(note) }
        switch item.kind {
        case .plainList:
            if reply.refusalNoted {
                out.append(Importer.refusalMessage(aiKey: item.prepared.aiKey, aiLabel: ai, registry: registry))
            }
            out.append("This reply wasn't in the usual format, so check each item before adding.")
        case .partial where reply.complete:
            out.append("Part of this reply was damaged, so check each item before adding.")
        default:
            break
        }
        if !reply.complete {
            let more = "\(ai) has more. Type continue in that chat, then paste the next reply here."
            out.append(item.kind == .partial ? "\(ai)'s reply was cut off, so only the complete items are listed. \(more)" : more)
        }
        if keepsOlder {
            out.append("This reply may be missing items, so it's added beside what \(ai) told you before instead of replacing it.")
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    SheetHeader(title: "Review before adding", close: onCancel)
                    Text(summary)
                        .font(Typo.bodyMedium)
                        .foregroundStyle(Tok.heading)
                        .accessibilityIdentifier("reviewSummary")
                    ForEach(notes, id: \.self) { MetaText($0) }
                    ForEach(banners, id: \.self) { text in
                        Text(text)
                            .font(Typo.meta)
                            .foregroundStyle(Tok.guessText)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Tok.guessBg))
                            .accessibilityIdentifier("reviewBanner")
                    }
                    ForEach(Array(reply.facts.enumerated()), id: \.offset) { index, fact in
                        row(index, fact)
                        RowDivider()
                    }
                }
                .padding(20)
            }
            VStack(spacing: 8) {
                Button("Add \(keptCount) \(keptCount == 1 ? "fact" : "facts")") { add() }
                    .buttonStyle(.primary)
                    .disabled(keptCount == 0)
                    .accessibilityIdentifier("reviewAdd")
                Button("Cancel", action: onCancel)
                    .buttonStyle(.textLink)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("reviewCancel")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Tok.surface)
        }
        .background(Tok.surface)
        .alert("Replace what \(ai) told you before? Your grades stay.", isPresented: Binding(
            get: { pendingReplace != nil }, set: { if !$0 { pendingReplace = nil } })) {
            Button("Replace", role: .destructive) { if let p = pendingReplace { onAdd(p) } }
            Button("Cancel", role: .cancel) { pendingReplace = nil }
        }
    }

    private func row(_ index: Int, _ fact: CleanFact) -> some View {
        let checked = !unticked.contains(index)
        let category = categories[index] ?? fact.category
        return HStack(alignment: .top, spacing: 10) {
            Button {
                if checked { unticked.insert(index) } else { unticked.remove(index) }
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(checked ? Tok.heading : Tok.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(fact.text)
            .accessibilityValue(checked ? "Will be added" : "Won't be added")
            .accessibilityAddTraits(checked ? .isSelected : [])
            .accessibilityIdentifier("reviewRow-\(index)")
            VStack(alignment: .leading, spacing: 6) {
                Text(fact.text)
                    .font(Typo.row)
                    .foregroundStyle(checked ? Tok.text : Tok.muted)
                    .strikethrough(!checked, color: Tok.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 11)
                    .accessibilityHidden(true)
                HStack(spacing: 8) {
                    Menu {
                        Picker("Category", selection: Binding(get: { category }, set: { categories[index] = $0 })) {
                            ForEach(FactCategory.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(category.title).font(Typo.tag)
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Tok.text)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 8)
                        .background(Capsule().stroke(Tok.pillBorder))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Category: \(category.title)")
                    .accessibilityHint("Changes the category")
                    .accessibilityIdentifier("reviewCategory-\(index)")
                    Tag(text: fact.basis == .stated ? "You told it" : "It guessed", style: fact.basis == .stated ? .told : .guessed)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func add() {
        var p = item.prepared
        p.reply.facts = reply.facts.enumerated().compactMap { index, fact in
            guard !unticked.contains(index) else { return nil }
            var f = fact
            if let c = categories[index] { f.category = c }
            return f
        }
        // Unticked facts stay off the map but are still in the reply, so the forget check sees them. Never saved.
        p.untickedKeys = Set(unticked.compactMap { reply.facts.indices.contains($0) ? Normalize.factKey(reply.facts[$0].text) : nil })
        if model.vault.replaces(p) {
            pendingReplace = p
        } else {
            onAdd(p)
        }
    }
}

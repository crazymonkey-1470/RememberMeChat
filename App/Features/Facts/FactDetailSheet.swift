import SwiftUI
import RMCCore

/// Fact detail (section 8.4): edit, sources, grade, move, delete, and ask to forget or delete.
struct FactDetailSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var factId: String
    @State private var editing = false
    @State private var draft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let fact = model.fact(factId) {
                    content(fact)
                } else {
                    SheetHeader(title: "Fact") { dismiss() }
                    BodyText("This fact isn't in your map anymore.", color: Tok.muted)
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func content(_ fact: Fact) -> some View {
        let state = model.vault.displayState(of: fact)
        SheetHeader(title: fact.category.title) { dismiss() }

        // Text and edit
        if editing {
            TextField("", text: $draft, axis: .vertical)
                .font(Typo.cardFact)
                .foregroundStyle(Tok.heading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tok.ground))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
                .accessibilityLabel("Fact text")
            HStack(spacing: 10) {
                Button("Cancel") { editing = false }.buttonStyle(.secondary)
                Button("Save") {
                    model.edit(fact.id, text: draft)
                    editing = false
                }
                .buttonStyle(.primary)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        } else {
            HStack(alignment: .top) {
                Text(fact.text)
                    .font(Typo.cardFact)
                    .foregroundStyle(Tok.heading)
                    .lineSpacing(22 * 0.3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detailText")
                Spacer(minLength: 8)
                Button {
                    draft = fact.text
                    editing = true
                } label: {
                    Text("Edit")
                        .font(Typo.bodyMedium)
                        .foregroundStyle(Tok.text)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if state != .told || fact.keptByYou || fact.edited {
            HStack(spacing: 6) {
                if state == .guessed { Tag(text: "Guessed", style: .guessed) }
                if let grade = model.vault.grades[fact.key]?.value { Tag(text: grade.label, style: .neutral) }
                if fact.keptByYou { Tag(text: "Kept by you", style: .neutral) }
                if fact.edited { Tag(text: "Edited", style: .neutral) }
            }
            }
        }

        // Sources
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Sources", icon: "link")
            if fact.sources.isEmpty {
                MetaText("No AI reports this anymore. It's kept because you confirmed or edited it.")
            }
            ForEach(Array(fact.sources.enumerated()), id: \.offset) { _, source in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(Tok.ai(source.aiKey)).frame(width: 10, height: 10).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(model.vault.label(for: source.aiKey)).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                            Tag(text: source.basis == .stated ? "You told it" : "It guessed", style: source.basis == .stated ? .told : .guessed)
                        }
                        let origin = model.vault.imports.first { $0.id == source.importId }?.origin ?? .asked
                        MetaText(origin == .settings ? ImportOrigin.settings.label : "\(ImportOrigin.asked.label), from \(source.source.label)")
                        if let since = source.since { MetaText("Learned it around \(since.label), by its own estimate") }
                        if source.originalText != fact.text { MetaText("It said: \u{201C}\(source.originalText)\u{201D}") }
                    }
                }
            }
        }
        .card()

        // Grade: the same four answers as the Grade page. Tapping the current one clears it.
        let current = model.vault.grades[fact.key]?.value
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach([GradeValue.yes, .no, .outdated, .notTold], id: \.self) { value in
                Button { model.grade(fact.id, current == value ? nil : value) } label: {
                    Text(value.label).multilineTextAlignment(.center)
                }
                .buttonStyle(.secondary)
                .overlay(Capsule().stroke(current == value ? Tok.heading : .clear, lineWidth: 2))
                .accessibilityAddTraits(current == value ? .isSelected : [])
            }
        }

        HStack(spacing: 10) {
            Menu {
                ForEach(FactCategory.allCases) { category in
                    Button(category.title) { model.move(fact.id, to: category) }
                        .disabled(category == fact.category)
                }
            } label: {
                Text("Move to…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.secondary)
            Button("Delete", role: .destructive) {
                model.deleteFact(fact.id)
                dismiss()
            }
            .buttonStyle(.secondary)
        }
        MetaText("Delete removes it from this app only.")

        // Forget and delete requests, per AI
        let keys = model.vault.aiKeys(of: fact)
        if !keys.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel("Ask them to forget it", icon: "eye.slash")
                ForEach(keys, id: \.self) { key in
                    let label = model.vault.label(for: key)
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            model.sheet = .forget(aiKey: key, factIds: [fact.id])
                        } label: {
                            HStack {
                                Circle().fill(Tok.ai(key)).frame(width: 8, height: 8)
                                Text("Ask \(label) to forget this")
                            }
                        }
                        .buttonStyle(.secondary)
                        if let status = model.vault.forgetStatus(factKey: fact.key, aiKey: key) {
                            MetaText(ForgetText.status(status, ai: label), color: status.isReported ? Tok.guessText : Tok.muted)
                        }
                        Button("Ask \(model.vault.company(for: key)) to delete it") {
                            model.sheet = .request(RequestSeed(aiKey: key, factKeys: [fact.key], kinds: [.delete, .suppress]))
                        }
                        .buttonStyle(.textLink)
                    }
                }
            }
            .card()
        }
    }
}

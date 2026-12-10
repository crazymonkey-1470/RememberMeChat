import SwiftUI
import RMCCore

/// The first result (Stage 1): right after a reply is added, one big number and two clear next steps.
/// This is the moment people came for, so it comes before the map, the tabs and everything else.
struct RevealSheet: View {
    var aiKey: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var copiedMore = false

    var body: some View {
        let label = model.vault.label(for: aiKey)
        let facts = model.vault.facts(reportedBy: aiKey)
        let guessed = facts.filter { fact in fact.sources.contains { $0.aiKey == aiKey && $0.basis == .inferred } }.count
        let sensitive = facts.filter { $0.category.isSensitive }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        // The 44 pt frame and hit shape go on the label, so the whole square is tappable.
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(Tok.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close")
                }
                VStack(alignment: .leading, spacing: 4) {
                    BodyText("\(label) thinks it knows", color: Tok.muted)
                    Text("\(facts.count)")
                        // Grows with Dynamic Type, and shrinks to fit the width rather than wrap or clip.
                        .font(.custom(Typo.grotesk, size: 106, relativeTo: .largeTitle))
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                        .foregroundStyle(Tok.ai(aiKey))
                    H1(facts.count == 1 ? "thing about you." : "things about you.")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("revealCount")

                VStack(alignment: .leading, spacing: 6) {
                    if guessed > 0 {
                        BodyText("It says \(guessed) of \(facts.count == 1 ? "it is a guess" : "them are its own guesses").")
                    }
                    if sensitive > 0 {
                        BodyText("\(sensitive) \(sensitive == 1 ? "is" : "are") about your health, the people in your life or what you believe.")
                    }
                }

                // A fresh reply that took the place of an older one: what changed (Dec 10).
                if let changes = model.vault.latestChanges(for: aiKey),
                   changes.at == model.vault.latestImport(for: aiKey, origin: .asked)?.importedAt {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("Since last time", icon: "arrow.triangle.2.circlepath")
                        BodyText(changes.line)
                        Button("See what changed") { model.open(.changes) }
                            .buttonStyle(.textLink)
                            .accessibilityIdentifier("revealChanges")
                    }
                    .card()
                }

                Button("Check which are right") {
                    model.tab = .grade
                    dismiss()
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("revealGrade")
                Button("Share this") { model.sheet = .resultsCard }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("revealShare")
                MetaText("Sharing shows numbers only, never what it knows.")
                Button(copiedMore ? "Copied. Paste it in the same chat in \(label)." : "Think it knows more? Copy a prompt that asks for the rest") {
                    Clipboard.copy(Prompts.more(aiKey: aiKey), sensitive: false)
                    copiedMore = true
                }
                .buttonStyle(.textLink)
                .accessibilityIdentifier("revealGetMore")
                if model.vault.suggestsTidy {
                    Button("Your AIs may say the same things in different words. Tidy up duplicates") { model.openTidy() }
                        .buttonStyle(.textLink)
                        .accessibilityIdentifier("revealTidy")
                }
            }
            .padding(20)
        }
    }
}

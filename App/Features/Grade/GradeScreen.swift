import SwiftUI
import RMCCore

/// "Does your AI really know you?" (section 8.5): a swipe deck plus per-AI scores.
struct GradeScreen: View {
    @Environment(AppModel.self) private var model
    @State private var offset: CGFloat = 0
    @State private var gradedThisSession = 0
    @State private var committing = false
    @State private var hapticTrigger = 0

    var body: some View {
        let deck = model.vault.gradeDeck()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Wordmark()
                H1("Does your AI really know you?")
                if model.vault.facts.isEmpty {
                    BodyText("Add an AI first. Then grade what it says it knows about you.", color: Tok.muted)
                    Button("Add an AI") { model.tab = .add }.buttonStyle(.primary)
                } else if let fact = deck.first {
                    deckView(fact: fact, deck: deck)
                } else {
                    caughtUp
                }
                scores
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(Tok.ground.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTrigger)
    }

    // MARK: Deck

    @ViewBuilder
    private func deckView(fact: Fact, deck: [Fact]) -> some View {
        let total = deck.count + gradedThisSession
        let index = min(gradedThisSession + 1, total)
        ZStack {
            if deck.count > 1 {
                RoundedRectangle(cornerRadius: 20).fill(Tok.surface).overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border))
                    .padding(.horizontal, 12).offset(y: 10).opacity(0.6)
            }
            GradeCard(fact: fact, vault: model.vault, counter: "\(index) of \(total) · swipe or tap",
                      progress: total > 0 ? Double(index) / Double(total) : nil)
                .offset(x: offset)
                .rotationEffect(.degrees(Double(offset / 18)))
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard !committing else { return }
                            offset = value.translation.width
                        }
                        .onEnded { value in
                            guard !committing else { return }
                            let dx = value.translation.width
                            if abs(dx) > 70 {
                                commit(fact, dx > 0 ? .yes : .no)
                            } else {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { offset = 0 }
                            }
                        }
                )
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("gradeCard")
                .accessibilityAction(named: GradeValue.yes.label) { commit(fact, .yes) }
                .accessibilityAction(named: GradeValue.no.label) { commit(fact, .no) }
                .accessibilityAction(named: GradeValue.outdated.label) { commit(fact, .outdated) }
                .accessibilityAction(named: GradeValue.notTold.label) { commit(fact, .notTold) }
                .id(fact.id)
        }
        .frame(minHeight: 260)

        HStack(spacing: 10) {
            Button { commit(fact, .no) } label: { Label(GradeValue.no.label, systemImage: "xmark") }
                .buttonStyle(.secondary)
                .accessibilityIdentifier("gradeNo")
            Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(.secondary)
                .disabled(model.gradeUndoStack.isEmpty)
                .accessibilityIdentifier("gradeUndo")
            Button { commit(fact, .yes) } label: { Label(GradeValue.yes.label, systemImage: "checkmark") }
                .buttonStyle(.primary)
                .accessibilityIdentifier("gradeYes")
        }
        .labelStyle(.titleOnly)

        // The two answers that need a word more than "right" or "wrong".
        HStack(alignment: .top, spacing: 16) {
            Button(GradeValue.outdated.label) { commit(fact, .outdated) }
                .accessibilityIdentifier("gradeOutdated")
            Spacer(minLength: 0)
            Button(GradeValue.notTold.label) { commit(fact, .notTold) }
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier("gradeNotTold")
        }
        .buttonStyle(.textLink)
        .padding(.horizontal, 8)
    }

    private func commit(_ fact: Fact, _ value: GradeValue) {
        guard !committing else { return }
        committing = true
        hapticTrigger += 1
        withAnimation(.easeIn(duration: 0.26)) { offset = value.isRight ? 600 : -600 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            model.grade(fact.id, value)
            gradedThisSession += 1
            offset = 0
            committing = false
        }
    }

    private func undo() {
        guard model.undoLastGrade() != nil else { return }
        gradedThisSession = max(0, gradedThisSession - 1)
        offset = 0
    }

    // MARK: Caught up

    private var caughtUp: some View {
        VStack(alignment: .leading, spacing: 14) {
            H2("You're all caught up")
            CardPreview(scale: 0.6, card: ResultsCardView(data: ResultsCardData.make(from: model.vault)), label: "Results card preview")
            Button("Share my results") { model.sheet = .resultsCard }
                .buttonStyle(.primary)
                .accessibilityIdentifier("shareResults")
            if let unchecked = model.vault.importedAIs.first(where: { SettingsCheck.canCheck($0, model: model) && !model.vault.checkedSettings(aiKey: $0) }) {
                Button("Check what \(model.vault.label(for: unchecked))'s settings show") { model.sheet = .settingsCheck(aiKey: unchecked) }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("checkSettingsCaughtUp")
                MetaText("Some of what it reported may not be on its own memory screen. Checking takes a minute.")
            }
            Button("Add another AI") { model.tab = .add }
                .buttonStyle(.secondary)
            if !model.gradeUndoStack.isEmpty {
                Button("Undo") { undo() }.buttonStyle(.textLink).accessibilityIdentifier("gradeUndo")
            }
        }
    }

    // MARK: What each AI knows

    @ViewBuilder
    private var scores: some View {
        let results = model.vault.results()
        if !results.perAI.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    H2("What each AI knows")
                    Spacer()
                    // Share any time there's something to show. When caught up, the primary "Share my results"
                    // button above does this, so it isn't repeated here.
                    if !model.vault.gradeDeck().isEmpty, results.knows > 0 {
                        Button("Share") { model.sheet = .resultsCard }
                            .buttonStyle(.textLink)
                            .accessibilityLabel("Share my results")
                            .accessibilityIdentifier("shareResultsEarly")
                    }
                }
                ForEach(results.perAI) { ai in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(Tok.ai(ai.aiKey)).frame(width: 12, height: 12).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ai.label).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                            MetaText(ai.line)
                            if ai.notInSettings == nil, SettingsCheck.canCheck(ai.aiKey, model: model) {
                                Button("Check its settings") { model.sheet = .settingsCheck(aiKey: ai.aiKey) }
                                    .buttonStyle(.textLink)
                                    .accessibilityLabel("Check \(ai.label)'s settings")
                                    .accessibilityIdentifier("checkSettings-\(ai.aiKey)")
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }
            .card()
            .padding(.top, 8)
        }
    }
}

struct GradeCard: View {
    var fact: Fact
    var vault: Vault
    var counter: String
    /// How far through the deck this card is, shown as a bar above the counter.
    var progress: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let keys = vault.aiKeys(of: fact)
        let guessed = fact.allInferred
        let names = HStack(spacing: 8) {
            AIDots(keys: keys, size: 10)
            Text(vault.aiNames(of: fact)).font(Typo.meta).foregroundStyle(Tok.muted)
        }
        let onlySettings = vault.origins(of: fact) == [.settings]
        let tag = Tag(text: onlySettings ? "In its settings" : guessed ? "It guessed" : "You told it",
                      style: guessed && !onlySettings ? .guessed : .told)
        VStack(alignment: .leading, spacing: 16) {
            let tags = HStack(spacing: 6) {
                if fact.category.isSensitive { Tag(text: "Sensitive", style: .neutral) }
                tag
            }
            if typeSize.isAccessibilitySize {
                // The tags wrap here: in one row, "Sensitive" and "You told it" made the card wider than the
                // screen at the largest sizes (overnight audit, Phase 5).
                VStack(alignment: .leading, spacing: 8) {
                    names
                    FlowLayout(spacing: 6) {
                        if fact.category.isSensitive { Tag(text: "Sensitive", style: .neutral) }
                        tag
                    }
                }
            } else {
                HStack(spacing: 8) { names; Spacer(); tags }
            }
            Text(fact.text)
                .font(Typo.cardFact)
                .foregroundStyle(Tok.heading)
                .lineSpacing(22 * 0.3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                if let progress { ProgressBar(fraction: progress) }
                Text(counter)
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
    }
}

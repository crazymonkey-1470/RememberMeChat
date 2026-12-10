import SwiftUI
import RMCCore

/// "Does your AI really know you?" (section 8.5). Round 1 is a swipe deck of what the AIs guessed (Andrew's idea,
/// Dec 10): a fact you told an AI is usually right, so the guesses are where it's wrong and where it shows how well
/// it reads you. Round 2 is an optional list of what it says you told it, for "out of date" and "I never told it".
struct GradeScreen: View {
    @Environment(AppModel.self) private var model
    @State private var offset: CGFloat = 0
    @State private var gradedThisSession = 0
    @State private var committing = false
    @State private var hapticTrigger = 0

    /// A swipe counts after this far.
    static let commitDistance: CGFloat = 70

    var body: some View {
        let deck = model.vault.guessDeck()
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Wordmark()
                    H1("Does your AI really know you?")
                    if model.vault.facts.isEmpty {
                        BodyText("Add an AI first. Then check what it guessed about you.", color: Tok.muted)
                        Button("Add an AI") { model.tab = .add }.buttonStyle(.primary)
                    } else if let fact = deck.first {
                        MetaText("Round 1 · What your AIs guessed about you")
                        deckView(fact: fact, deck: deck, cardHeight: Self.cardHeight(screen: geo.size.height))
                    } else {
                        caughtUp
                    }
                    scores
                }
                .padding(20)
                .padding(.bottom, 24)
            }
        }
        .background(Tok.ground.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTrigger)
    }

    /// The card takes about half the screen, so the middle of the screen is the thing you swipe (Andrew, Dec 10).
    static func cardHeight(screen: CGFloat) -> CGFloat { max(300, screen * 0.5) }

    // MARK: Deck

    @ViewBuilder
    private func deckView(fact: Fact, deck: [Fact], cardHeight: CGFloat) -> some View {
        let total = deck.count + gradedThisSession
        let index = min(gradedThisSession + 1, total)
        // "Right, but I never told it" only means something when an AI says you told it.
        let claimsTold = fact.sources.contains { $0.basis == .stated }
        ZStack {
            if deck.count > 1 {
                RoundedRectangle(cornerRadius: 20).fill(Tok.surface).overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border))
                    .padding(.horizontal, 12).offset(y: 10).opacity(0.6)
            }
            GradeCard(fact: fact, vault: model.vault, counter: "\(index) of \(total) · swipe or tap",
                      progress: total > 0 ? Double(index) / Double(total) : nil, minHeight: cardHeight)
                .overlay { SwipeTint(offset: offset) }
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
                            if abs(dx) > Self.commitDistance {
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
                .id(fact.id)
        }
        .frame(minHeight: cardHeight)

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

        // The answers that need a word more than "right" or "wrong".
        HStack(alignment: .top, spacing: 16) {
            Button(GradeValue.outdated.label) { commit(fact, .outdated) }
                .accessibilityIdentifier("gradeOutdated")
            Spacer(minLength: 0)
            if claimsTold {
                Button(GradeValue.notTold.label) { commit(fact, .notTold) }
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("gradeNotTold")
            }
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

    @ViewBuilder
    private var caughtUp: some View {
        let guessed = model.vault.guessScores().contains { $0.guesses > 0 }
        VStack(alignment: .leading, spacing: 14) {
            H2(guessed ? "You've checked every guess" : "No guesses to check")
            if !guessed {
                BodyText("Your AIs only listed what they say you told them.", color: Tok.muted)
            }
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
            ToldList()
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
        let guesses = Dictionary(uniqueKeysWithValues: model.vault.guessScores().map { ($0.aiKey, $0) })
        if !results.perAI.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    H2("What each AI knows")
                    Spacer()
                    // Share any time there's something to show. When caught up, the primary "Share my results"
                    // button above does this, so it isn't repeated here.
                    if !model.vault.guessDeck().isEmpty, results.knows > 0 {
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
                            if let guess = guesses[ai.aiKey] { MetaText(guess.headline) }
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

/// Green with "Right" as the card goes right, red with "Wrong" as it goes left, stronger the further it goes, so
/// you can see which way it will count before you let go. Decorative: the buttons and VoiceOver actions say the same.
struct SwipeTint: View {
    var offset: CGFloat

    var body: some View {
        let strength = min(abs(offset) / GradeScreen.commitDistance, 1)
        let right = offset > 0
        let color = right ? Tok.yes : Tok.no
        ZStack(alignment: right ? .topLeading : .topTrailing) {
            RoundedRectangle(cornerRadius: 20)
                .fill(color.opacity(0.2 * strength))
            if strength > 0.05 {
                Text(right ? GradeValue.yes.label : GradeValue.no.label)
                    .font(Typo.h1)
                    .foregroundStyle(color)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 2))
                    .rotationEffect(.degrees(right ? -12 : 12))
                    .opacity(strength)
                    .padding(24)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Round 2: what each AI says you told it. A list, not swipes: mark only what's wrong, out of date or never told;
/// everything else counts as fine. Marks can be changed or cleared.
struct ToldList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let told = model.vault.toldList()
        if !told.isEmpty {
            CardSection("Round 2 · What it says you told it", icon: "text.bubble", trailing: "\(told.count)") {
                MetaText("Optional. Mark only what's wrong, out of date or never told. Everything else counts as fine.")
                    .padding(.bottom, 6)
                ForEach(Array(told.enumerated()), id: \.element.id) { index, fact in
                    ToldRow(fact: fact, index: index)
                }
            }
        }
    }
}

struct ToldRow: View {
    @Environment(AppModel.self) private var model
    var fact: Fact
    var index: Int

    static let choices: [GradeValue] = [.no, .outdated, .notTold, .yes]

    var body: some View {
        let current = model.vault.grades[fact.key]?.value
        VStack(spacing: 0) {
            RowDivider()
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(fact.text)
                        .font(Typo.row)
                        .foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                    MetaText(model.vault.aiNames(of: fact))
                }
                Spacer(minLength: 8)
                Menu {
                    ForEach(Self.choices, id: \.self) { value in
                        Button(value.label) { model.grade(fact.id, value) }
                    }
                    if current != nil {
                        Button("Clear my mark", role: .destructive) { model.grade(fact.id, nil) }
                    }
                } label: {
                    Text(current.map(Self.short) ?? "Mark")
                        .font(Typo.metaMedium)
                        .foregroundStyle(Self.color(current))
                        .padding(.horizontal, 12)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(Capsule().stroke(Tok.pillBorder, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .accessibilityLabel("Mark: \(fact.text)")
                .accessibilityValue(current?.label ?? "Not marked")
                .accessibilityIdentifier("toldMark-\(index)")
            }
            .padding(.vertical, 8)
        }
    }

    static func short(_ value: GradeValue) -> String {
        switch value {
        case .yes: return "Fine"
        case .no: return "Wrong"
        case .outdated: return "Out of date"
        case .notTold: return "Never told"
        }
    }

    static func color(_ value: GradeValue?) -> Color {
        guard let value else { return Tok.text }
        return value.isRight ? Tok.text : Tok.danger
    }
}

struct GradeCard: View {
    var fact: Fact
    var vault: Vault
    var counter: String
    /// How far through the deck this card is, shown as a bar above the counter.
    var progress: Double?
    /// The card fills at least this height, with the counter at the bottom.
    var minHeight: CGFloat = 0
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
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 8) {
                if let progress { ProgressBar(fraction: progress) }
                Text(counter)
                    .font(Typo.meta)
                    .foregroundStyle(Tok.muted)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
    }
}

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
            GradeCard(fact: fact, vault: model.vault, counter: "\(index) of \(total) · swipe or tap")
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
                .accessibilityAction(named: "That's me") { commit(fact, .yes) }
                .accessibilityAction(named: "Not me") { commit(fact, .no) }
                .id(fact.id)
        }
        .frame(minHeight: 260)

        HStack(spacing: 10) {
            Button { commit(fact, .no) } label: { Label("Not me", systemImage: "xmark") }
                .buttonStyle(.secondary)
                .accessibilityIdentifier("gradeNo")
            Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(.secondary)
                .disabled(model.gradeUndoStack.isEmpty)
                .accessibilityIdentifier("gradeUndo")
            Button { commit(fact, .yes) } label: { Label("That's me", systemImage: "checkmark") }
                .buttonStyle(.primary)
                .accessibilityIdentifier("gradeYes")
        }
        .labelStyle(.titleOnly)
    }

    private func commit(_ fact: Fact, _ value: GradeValue) {
        guard !committing else { return }
        committing = true
        hapticTrigger += 1
        withAnimation(.easeIn(duration: 0.26)) { offset = value == .yes ? 600 : -600 }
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
            CardPreview(scale: 0.6, card: ResultsCardView(data: ResultsCardData.make(from: model.vault)))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Results card preview")
            Button("Share my results") { model.sheet = .resultsCard }
                .buttonStyle(.primary)
                .accessibilityIdentifier("shareResults")
            Button("Add another AI") { model.tab = .add }
                .buttonStyle(.secondary)
            if !model.gradeUndoStack.isEmpty {
                Button("Undo") { undo() }.buttonStyle(.textLink).accessibilityIdentifier("gradeUndo")
            }
        }
    }

    // MARK: Scores

    @ViewBuilder
    private var scores: some View {
        let list = model.vault.scores()
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                H2("Who knows you best")
                ForEach(list) { score in
                    HStack(spacing: 12) {
                        ScoreRing(percent: score.percent, color: Tok.ai(score.aiKey), size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(score.label).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                            MetaText(score.line)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 8)
        }
    }
}

struct GradeCard: View {
    var fact: Fact
    var vault: Vault
    var counter: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let keys = vault.aiKeys(of: fact)
        let guessed = fact.allInferred
        let names = HStack(spacing: 8) {
            AIDots(keys: keys, size: 10)
            Text(vault.aiNames(of: fact)).font(Typo.meta).foregroundStyle(Tok.muted)
        }
        let tag = Tag(text: guessed ? "It guessed" : "You told it", style: guessed ? .guessed : .told)
        VStack(alignment: .leading, spacing: 16) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { names; tag }
            } else {
                HStack(spacing: 8) { names; Spacer(); tag }
            }
            Text(fact.text)
                .font(Typo.cardFact)
                .foregroundStyle(Tok.heading)
                .lineSpacing(22 * 0.3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            Text(counter)
                .font(Typo.meta)
                .foregroundStyle(Tok.muted)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Tok.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
    }
}

/// A score ring: the AI color over the pill-border track, with the percent inside.
struct ScoreRing: View {
    var percent: Int?
    var color: Color
    var size: CGFloat
    var lineWidth: CGFloat = 4
    var fontSize: CGFloat? = nil
    /// In the app the ring grows with the text size, so the percent can too. Share cards pass `fontSize` and stay fixed.
    @ScaledMetric(relativeTo: .caption2) private var scale: CGFloat = 1

    var body: some View {
        let side = fontSize == nil ? size * scale : size
        ZStack {
            Circle().stroke(Tok.pillBorder, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(percent ?? 0) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // No score yet: an empty ring (the row's text says how many more to grade).
            if let percent {
                Text("\(percent)%")
                    .font(fontSize.map { Font.custom(Typo.interMedium, fixedSize: $0) } ?? Typo.tag)
                    .foregroundStyle(Tok.text)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(lineWidth)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

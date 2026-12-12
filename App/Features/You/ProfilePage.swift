import SwiftUI
import RMCCore

/// "Your AI profile" (Andrew, Dec 10): the profile your AIs keep on you, laid out like one, then the text to copy
/// into a new chat (section 8.7, which was a sheet on the map before).
struct ProfilePage: View {
    @Environment(AppModel.self) private var model
    @State private var includeGuesses = false
    @State private var includeSensitive = false
    @State private var copied = false
    @State private var showText = false

    var body: some View {
        let options = ProfileOptions(includeGuesses: includeGuesses, includeSensitive: includeSensitive)
        let text = model.vault.profileText(options: options, date: Date())
        let leftOut = model.vault.sensitiveLeftOut(options: options)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ProfileDossier()

                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("Copy my profile", icon: "doc.on.doc")
                    BodyText("Paste it into a new chat or your AI's custom instructions, so it starts from what's right.")
                    Toggle("Include guesses I haven't graded", isOn: $includeGuesses)
                        .font(Typo.body).foregroundStyle(Tok.text)
                    Toggle("Include sensitive things", isOn: $includeSensitive)
                        .font(Typo.body).foregroundStyle(Tok.text)
                        .accessibilityIdentifier("includeSensitive")
                    MetaText(includeSensitive
                             ? "Health, money, where you live, how to reach you, the people close to you, beliefs and legal matters are in the text. Check it before you paste it anywhere."
                             : (leftOut == 0 ? "Nothing sensitive found to leave out." : "Leaves out \(Plural.things(leftOut)) about health, money, where you live, how to reach you, people, beliefs or legal matters."))
                        .accessibilityIdentifier("sensitiveNote")
                    Button(copied ? "Copied" : "Copy") {
                        Clipboard.copy(text, sensitive: true)
                        copied = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(2))
                            copied = false
                        }
                    }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("copyProfile")
                    DisclosureGroup(isExpanded: $showText) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(text)
                                .font(Typo.row)
                                .foregroundStyle(Tok.text)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("profileText")
                            MetaText("\(text.count) characters")
                        }
                        .padding(.top, 8)
                    } label: {
                        Text("See the text").font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    }
                    .tint(Tok.muted)
                }
                .card()
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }
}

/// The profile itself: a header with who keeps it, the numbers, then what it says under each heading. Guesses are
/// marked, so it reads the way the AIs see you, not as settled fact.
struct ProfileDossier: View {
    @Environment(AppModel.self) private var model
    /// The topics tapped open. All start closed, so the profile reads as its topics and their counts first.
    @State private var open: Set<String> = []

    var body: some View {
        let vault = model.vault
        let visible = vault.visibleFacts
        let groups = vault.topicGroups(facts: visible)
        let all = Set(groups.map(\.id))
        let guesses = visible.filter { vault.isGuess($0) }.count
        let shared = visible.filter { Set($0.sources.map(\.aiKey)).count > 1 }.count
        VStack(alignment: .leading, spacing: 0) {
            // A strip in the colors of the AIs that keep this profile.
            HStack(spacing: 0) {
                ForEach(vault.importedAIs, id: \.self) { key in Rectangle().fill(Tok.ai(key)) }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 14) {
                    // Not hidden: the audit flags text on screen that VoiceOver can't reach (Xcode 27.2).
                    YouNode(diameter: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AI PROFILE")
                            .font(Typo.wordmark)
                            .tracking(1.5)
                            .foregroundStyle(Tok.muted)
                        Text("You, as your AIs see you")
                            .font(Typo.h1)
                            .foregroundStyle(Tok.heading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("profileTitle")
                        MetaText("Kept by \(vault.importedAIs.map { vault.label(for: $0) }.joined(separator: ", ")) · as of \(DateText.long(Date()))")
                    }
                }

                StatRow(stats: [Stat(value: "\(visible.count)", label: visible.count == 1 ? "thing" : "things"),
                                Stat(value: "\(guesses)", label: guesses == 1 ? "guess" : "guesses", tint: Tok.guessText),
                                Stat(value: "\(shared)", label: "in common")],
                        summary: "\(Plural.things(visible.count)), \(guesses) guessed, \(shared) known by more than one AI")

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MetaText("Tap a topic to see what's in it.")
                        Spacer(minLength: 8)
                        // By set, not by count: a topic left open after its facts went doesn't count (Codex review, Dec 11).
                        OpenAllButton(allOpen: open.isSuperset(of: all)) {
                            open = open.isSuperset(of: all) ? [] : all
                        }
                        .accessibilityIdentifier("profileOpenAll")
                    }
                    ForEach(groups) { group in
                        FoldingSection(title: group.title, count: group.facts.count, identifier: "profileTopic-\(group.id)",
                                       card: false,
                                       expanded: Binding(get: { open.contains(group.id) },
                                                         set: { if $0 { open.insert(group.id) } else { open.remove(group.id) } })) {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(group.facts) { fact in
                                    ProfileLine(fact: fact)
                                }
                            }
                        }
                    }
                }

                MetaText("What AI Knows puts this together on this iPhone, from what each AI said. Grade the guesses to make it right.")
            }
            .padding(18)
        }
        .background(RoundedRectangle(cornerRadius: 22).fill(Tok.raised))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Tok.border, lineWidth: 1))
    }
}

/// One line of the profile: the fact, who said it, and "Guessed" when that's how it got there. Opens the fact.
struct ProfileLine: View {
    @Environment(AppModel.self) private var model
    var fact: Fact

    var body: some View {
        let state = model.vault.displayState(of: fact)
        Button { model.sheet = .detail(factId: fact.id) } label: {
            HStack(alignment: .top, spacing: 10) {
                AIDots(keys: model.vault.aiKeys(of: fact), size: 7, hollow: state == .guessed)
                    .frame(width: 26, alignment: .leading)
                    .padding(.top, 7)
                Text(fact.text)
                    .font(Typo.row)
                    .foregroundStyle(Tok.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if state == .guessed { Tag(text: "Guessed", style: .guessed) }
                if state == .confirmed {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tok.muted)
                        .padding(.top, 4)
                        .accessibilityLabel("Confirmed")
                }
            }
            // A full-sized hit area for each fact (Codex review, Dec 11).
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the fact")
    }
}

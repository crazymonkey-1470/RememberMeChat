import SwiftUI
import RMCCore

/// Make an AI forget (section 8.9). One AI at a time.
struct ForgetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var initialAI: String?
    var preselected: [String]

    @State private var aiKey: String?
    @State private var selected: Set<String> = []
    @State private var copied = false
    @State private var reminderNote: String?

    var body: some View {
        let ai = currentAI
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(title: "Make an AI forget") { dismiss() }
                if let ai {
                    content(ai)
                } else {
                    BodyText("Add an AI first. Then you can ask it to forget things.", color: Tok.muted)
                }
            }
            .padding(20)
        }
        .onAppear {
            if aiKey == nil {
                aiKey = startingAI
                selected = defaultSelection(for: aiKey)
            }
        }
    }

    private var currentAI: String? { aiKey ?? startingAI }

    private var startingAI: String? {
        if let initialAI, model.vault.importedAIs.contains(initialAI) { return initialAI }
        let keys = preselected.compactMap { model.fact($0) }.flatMap { model.vault.aiKeys(of: $0) }
        return keys.first ?? model.vault.importedAIs.first
    }

    private func defaultSelection(for ai: String?) -> Set<String> {
        guard let ai else { return [] }
        let offered = model.vault.facts(reportedBy: ai)
        let ids = Set(offered.map(\.id))
        var set = Set(preselected.filter { ids.contains($0) })
        for fact in offered where model.vault.isWrong(fact.key) { set.insert(fact.id) }
        return set
    }

    @ViewBuilder
    private func content(_ ai: String) -> some View {
        let label = model.vault.label(for: ai)
        let info = model.registry.info(for: ai)
        let known = model.registry.isKnown(ai)
        let offered = model.vault.facts(reportedBy: ai)

        // 1. Pick the AI and facts
        step(1, "Pick the AI and facts") {
            if model.vault.importedAIs.count > 1 {
                FlowChips(choices: model.vault.importedAIs, selected: ai, label: { model.vault.label(for: $0) }, color: { Tok.ai($0) }) { key in
                    aiKey = key
                    selected = defaultSelection(for: key)
                    copied = false
                }
            }
            if offered.isEmpty {
                MetaText("\(label) doesn't report anything right now.")
            }
            VStack(spacing: 0) {
                ForEach(offered) { fact in
                    CheckRow(title: fact.text,
                             subtitle: model.vault.isWrong(fact.key) ? model.vault.grades[fact.key].map { "You said: \($0.value.label.lowercased())" } : nil,
                             checked: selected.contains(fact.id)) {
                        if selected.contains(fact.id) { selected.remove(fact.id) } else { selected.insert(fact.id) }
                        copied = false
                    }
                    .accessibilityIdentifier("forgetFact-\(fact.id)")
                }
            }
        }

        // 2. Copy the request
        step(2, "Copy the request") {
            Button(copied ? "Copied" : "Copy the request") { copy(ai) }
                .buttonStyle(.primary)
                .disabled(selected.isEmpty)
                .accessibilityIdentifier("copyForget")
            MetaText(selected.isEmpty ? "Tick at least one fact." : "\(selected.count) \(selected.count == 1 ? "fact" : "facts") ticked.")
        }

        // 3. Then clean up
        step(3, "Then clean up") {
            VStack(spacing: 0) {
                checkRow(ai, "paste", "Paste it into \(label)", button: known ? ("Open \(label)", { open(ai, website: info.website) }) : nil)
                if known {
                    checkRow(ai, "memory", "Check \(label)'s memory settings: \(info.controls.memory)")
                    checkRow(ai, "chats", "Delete the chats it came from: \(info.controls.chats)")
                    checkRow(ai, "training", "Turn off training if you want: \(info.controls.training)")
                    if let privateMode = info.controls.privateMode {
                        checkRow(ai, "private", "Use \(privateMode) for things you don't want remembered")
                    }
                }
                checkRow(ai, "recheck", "Import \(label) again in a few days to check",
                         button: ("Remind me in 3 days", { remind(ai, label: label) }))
                if let reminderNote { MetaText(reminderNote).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 34) }
                checkRow(ai, "request", "Want the company to delete its copy too? Start a privacy request",
                         button: ("Start a privacy request", {
                             let keys = selected.compactMap { model.fact($0)?.key }
                             model.sheet = .request(RequestSeed(aiKey: ai, factKeys: keys, kinds: [.delete, .suppress]))
                         }))
            }
        }

        MetaText("Asking an AI to forget changes its memory, not the company's copy of your chats. 'No longer reported' means \(label) stopped listing it when asked.")
    }

    @ViewBuilder
    private func step<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(number)").font(Typo.metaMedium).foregroundStyle(Tok.onHeading)
                    .frame(width: 22, height: 22).background(Circle().fill(Tok.heading))
                    .accessibilityHidden(true)
                H2(title)
            }
            content()
        }
    }

    private func checkRow(_ ai: String, _ id: String, _ title: String, button: (String, () -> Void)? = nil) -> some View {
        let ticked = model.vault.forgetChecklist(aiKey: ai, step: id)
        let asked = model.vault.forgetRequests.values.contains { $0.asks.contains { $0.aiKey == ai } }
        return VStack(alignment: .leading, spacing: 2) {
            CheckRow(title: title, checked: ticked) {
                if !asked { copy(ai) }
                model.setChecklist(aiKey: ai, step: id, ticked: !ticked)
            }
            .disabled(!asked && selected.isEmpty)
            if let button {
                Button(button.0, action: button.1)
                    .buttonStyle(.textLink)
                    .padding(.leading, 34)
            }
        }
    }

    private func copy(_ ai: String) {
        let facts = model.vault.facts(reportedBy: ai).filter { selected.contains($0.id) }
        guard !facts.isEmpty else { return }
        Clipboard.copy(Prompts.forget(facts: facts.map(\.text)), sensitive: true)
        model.askToForget(aiKey: ai, factIds: facts.map(\.id))
        copied = true
    }

    /// The AI's app if it's on this iPhone, else its website.
    private func open(_ ai: String, website: String) {
        let links = AppLinks.open(ai, website: website)
        Task { await AppOpener.open(links) }
    }

    private func remind(_ ai: String, label: String) {
        let date = Reminders.nineAM(on: Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date())
        Task { @MainActor in
            let ok = await Reminders.schedule(id: "recheck-\(ai)", title: "Check \(label) again",
                                              body: "Import \(label) again to see if it still remembers what you asked it to forget.", at: date)
            reminderNote = ok ? "Reminder set for \(DateText.short(date))." : "Reminders are off for What AI Knows. Turn them on in Settings."
        }
    }
}

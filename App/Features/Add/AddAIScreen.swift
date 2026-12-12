import SwiftUI
import RMCCore

/// Add an AI (section 8.2): pick the AI, copy the prompt, paste the reply.
struct AddAIScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picked: String?
    @State private var otherName = ""
    @State private var reply = ""
    @State private var copied = false
    @State private var copiedMore = false
    @State private var showPrompt = false
    @State private var error: String?
    @State private var notices: [String] = []
    @State private var review: ReviewItem?
    @State private var showTrouble = false
    @State private var confirmClearSample = false
    /// True while a paste is being read off the main thread.
    @State private var reading = false
    @FocusState private var editorFocused: Bool

    private let choices = ["chatgpt", "claude", "gemini", "grok", "copilot", "muse", "other"]

    private var pickedKey: String { picked ?? defaultKey }

    private var defaultKey: String {
        let imported = Set(model.vault.importedAIs)
        return model.registry.known.map(\.key).first { !imported.contains($0) } ?? "chatgpt"
    }

    private var aiLabel: String {
        if pickedKey == "other" {
            let name = otherName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? "the AI" : name
        }
        return model.registry.label(for: pickedKey)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                H1("Add an AI")

                step(1, "Which AI?") {
                    FlowChips(choices: choices, selected: pickedKey, label: { $0 == "other" ? "Other" : model.registry.label(for: $0) },
                              color: { $0 == "other" ? nil : Tok.ai($0) }) { key in
                        picked = key
                        copied = false
                        copiedMore = false
                        error = nil
                    }
                    if pickedKey == "other" {
                        TextField("", text: $otherName, prompt: Text("Name of the AI").foregroundStyle(Tok.muted))
                            .font(Typo.body)
                            .foregroundStyle(Tok.text)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
                            .accessibilityLabel("Name of the AI")
                    }
                }

                step(2, "Copy the prompt") {
                    Button(copied ? "Copied" : "Copy the prompt") { copyPrompt() }
                        .buttonStyle(.primary)
                        .accessibilityIdentifier("copyPrompt")
                    if pickedKey != "other", !model.registry.info(for: pickedKey).website.isEmpty {
                        Button(openTitle) {
                            let text = prompt
                            copyPrompt(text)
                            let links = AppLinks.newChat(pickedKey, website: model.registry.info(for: pickedKey).website, prompt: text)
                            Task { await AppOpener.open(links) }
                        }
                        .buttonStyle(.secondary)
                        .accessibilityIdentifier("openAI")
                    }
                    MetaText(openHelp)
                    if pickedKey == "gemini" || pickedKey == "copilot" {
                        ShareLink(item: prompt) {
                            Label("Share prompt…", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityHint("Choose \(aiLabel) if it appears in the share sheet.")
                        .accessibilityIdentifier("sharePrompt")
                    }
                    if pickedKey != "other", let tip = model.registry.info(for: pickedKey).tip {
                        MetaText(tip).accessibilityIdentifier("aiTip")
                    }
                    MetaText("Using \(aiLabel) on a Mac? Copy the prompt here and paste it there. With the same Apple Account on both, what you copy on one pastes on the other.")
                    if model.vault.importedAIs.contains(pickedKey) {
                        getMore
                    }
                    DisclosureGroup(isExpanded: $showPrompt) {
                        Text(prompt)
                            .font(Typo.mono)
                            .foregroundStyle(Tok.text)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    } label: {
                        Text("See the prompt").font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    }
                    .tint(Tok.muted)
                }

                step(3, "Paste the reply") {
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.joined(separator: "\n")
                        Task { @MainActor in
                            reply = text
                            error = nil
                        }
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.titleAndIcon)
                    .tint(Tok.surface)
                    ZStack(alignment: .topLeading) {
                        if reply.isEmpty {
                            Text("Paste \(aiLabel)'s reply here")
                                .font(Typo.body)
                                .foregroundStyle(Tok.muted)
                                .padding(.horizontal, 17)
                                .padding(.vertical, 20)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $reply)
                            .font(Typo.mono)
                            .foregroundStyle(Tok.text)
                            .scrollContentBackground(.hidden)
                            .padding(12)
                            .frame(minHeight: 160)
                            .focused($editorFocused)
                            .accessibilityLabel("Paste \(aiLabel)'s reply here")
                            .accessibilityIdentifier("replyEditor")
                    }
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(error == nil ? Tok.pillBorder : Tok.danger))
                    if let error {
                        Text(error).font(Typo.meta).foregroundStyle(Tok.danger).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("importError")
                    }
                    ForEach(notices, id: \.self) { MetaText($0, color: Tok.guessText) }
                    // With a reply in the box, the button is pinned at the bottom of the screen instead (below), so a
                    // long reply never hides it (Andrew, Dec 10).
                    if !hasReply {
                        Button("Add to my map") { start() }
                            .buttonStyle(.primary)
                            .disabled(true)
                            .accessibilityIdentifier("addToMap")
                    }
                    MetaText("Or in \(aiLabel), select the reply's text › Share › What AI Knows. Not its share-link button: that makes the chat public.")
                    DisclosureGroup(isExpanded: $showTrouble) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(troubleLines, id: \.self) { MetaText($0) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    } label: {
                        Text("Having trouble?").font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    }
                    .tint(Tok.muted)
                    .accessibilityIdentifier("havingTrouble")
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasReply { addBar }
        }
        .background(Tok.ground.ignoresSafeArea())
        .sheet(item: $review) { item in
            ReviewSheet(item: item, onAdd: { finish($0) }, onCancel: { review = nil })
                .rmcSheet()
        }
        .task { fillDebugPaste() }
        .onChange(of: model.sharedReply, initial: true) { _, text in
            if let text { openShared(text) }
        }
        .alert("Clear the sample person?", isPresented: $confirmClearSample) {
            Button("Clear sample", role: .destructive) {
                // If your saved map can't be opened, the sample stays and nothing is added.
                guard model.clearSample() else { return }
                model.tab = .add
                start()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The sample is removed before your own AI is added, so the two never mix.")
        }
    }

    private var hasReply: Bool { !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// A reply this long (in bytes) gets a note that reading it can take a moment.
    static let longReply = 20_000

    /// "Add to my map", pinned above the tab bar (and the keyboard) once there's a reply to add.
    private var addBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(reading ? "Reading…" : "Add to my map") { start() }
                .buttonStyle(.primary)
                .disabled(reading)
                .accessibilityIdentifier("addToMap")
            if reading || reply.utf8.count > Self.longReply {
                MetaText("Long replies can take a few seconds to read.")
                    .accessibilityIdentifier("longReplyNote")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Tok.ground)
        .overlay(alignment: .top) { Rectangle().fill(Tok.border).frame(height: 1) }
    }

    /// "Get more" (Dec 10): for an AI that's already on the map. Some AIs, like Grok, look things up in past chats
    /// when asked and return only a slice; asking again, topic by topic, gets more. Its full reply takes the place
    /// of the last one, and What changed shows the difference.
    private var getMore: some View {
        VStack(alignment: .leading, spacing: 8) {
            RowDivider().padding(.vertical, 4)
            Text("\(aiLabel) is on your map. Think it knows more?").font(Typo.bodyMedium).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
            MetaText("Send this in the same chat as before. It asks for everything again, topic by topic. Paste the reply below: it takes the place of the last one.")
            Button(copiedMore ? "Copied" : "Copy the Get more prompt") {
                Clipboard.copy(Prompts.more(aiKey: pickedKey), sensitive: false)
                copiedMore = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    copiedMore = false
                }
            }
            .buttonStyle(.secondary)
            .accessibilityIdentifier("copyMorePrompt")
        }
    }

    @ViewBuilder
    private func step<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(number)").font(Typo.metaMedium).foregroundStyle(Tok.onHeading)
                    .frame(width: 24, height: 24).background(Circle().fill(Tok.heading))
                    .accessibilityHidden(true)
                H2(title)
            }
            content()
        }
        // Each step on its own card, like the rest of the app's groups (design pass).
        .card()
    }

    private func copyPrompt(_ text: String? = nil) {
        Clipboard.copy(text ?? prompt, sensitive: false)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func pickedIdentity() -> (key: String, label: String) {
        if pickedKey == "other" {
            let name = otherName.trimmingCharacters(in: .whitespaces)
            return model.registry.match(name.isEmpty ? "Other AI" : name)
        }
        return (pickedKey, model.registry.label(for: pickedKey))
    }

    private func start() {
        editorFocused = false
        error = nil
        notices = []
        if model.isSample {
            confirmClearSample = true
            return
        }
        let identity = pickedIdentity()
        let text = reply
        let registry = model.registry
        reading = true
        Task {
            // Read off the main thread, so a long paste never freezes the screen. A paste over the limit is refused
            // before it's read (`ReplyParser.maxBytes`).
            let outcome = await Task.detached(priority: .userInitiated) {
                Importer.read(text, pickedKey: identity.key, pickedLabel: identity.label, registry: registry)
            }.value
            reading = false
            switch outcome {
            case .refusal(let key, let label):
                error = Importer.refusalMessage(aiKey: key, aiLabel: label, registry: registry)
            case .failure(let failure):
                error = Self.message(for: failure, ai: identity.label)
            case .ok, .partial, .plainList:
                review = ReviewItem(outcome)
            }
        }
    }

    static func message(for failure: ParseError, ai: String) -> String {
        switch failure {
        case .noJSON: return "That doesn't look like the reply. Copy the whole code block from \(ai) and paste it here."
        case .zeroFacts: return "\(ai) didn't list anything. Check that memory is on in \(ai)'s settings, or tell it a few things about yourself and try again."
        case .templateOnly: return Importer.templateMessage(aiLabel: ai)
        case .broken: return "Part of the reply is missing or broken. Copy the whole code block again."
        case .tooLong: return ReplyParser.tooLongMessage(ai: ai)
        case .mixedAIs(let names): return ReplyParser.mixedMessage(names)
        }
    }

    /// The prompt for the AI picked: the master prompt, with where to look for the AIs that need telling.
    private var prompt: String { Prompts.master(for: pickedKey, registry: model.registry) }

    /// Step 2's helper. "Open ChatGPT" copies the prompt and opens the AI's app (its website if the app isn't on this
    /// iPhone); for the AIs in `PromptLink.prefill` the link carries the prompt too.
    private var openTitle: String {
        switch pickedKey {
        case "copilot": return "Copy & open Copilot on the web"
        case "gemini": return "Copy & open Gemini"
        default: return "Open \(aiLabel)"
        }
    }

    private var openHelp: String {
        if pickedKey == "gemini" || pickedKey == "copilot" {
            return "In a new personal chat, paste the copied prompt and send it. You can also choose \(aiLabel) from Share prompt if it appears there."
        }
        if pickedKey == "claude" || pickedKey == "grok" {
            return "Open \(aiLabel) copies the prompt and tries to fill it in. If the chat is empty, paste it. Send once, then wait for the full reply. Use your personal account."
        }
        let account = "Use a personal account, not a work one."
        if pickedKey == "other" { return "Open a new chat in \(aiLabel), paste it, and send. \(account)" }
        if PromptLink.fillsPrompt(pickedKey) {
            return "Open \(aiLabel) copies the prompt and starts a new chat with it, in the \(aiLabel) app if it's on this iPhone. If the prompt isn't there, paste it. Then send. \(account)"
        }
        let appLinks = AppLinks.open(pickedKey, website: model.registry.info(for: pickedKey).website)
        let destination = appLinks.app.isEmpty ? "opens its website" : "tries the app first, then its website"
        return "Open \(aiLabel) copies the prompt and \(destination). Start a new chat, paste the prompt, and send. \(account)"
    }

    /// "Having trouble?" (phase 2, 6.3), for the AI picked.
    private var troubleLines: [String] {
        let memory = pickedKey == "other" ? "" : model.registry.info(for: pickedKey).controls.memory
        return [
            memory.isEmpty ? "Make sure memory is on in its settings." : "Make sure memory is on: \(memory)",
            "Start a new chat and paste the prompt exactly as copied.",
            "If \(aiLabel) says it can't, ask it in plain words what it remembers about you, and paste that reply. What AI Knows can read a plain list too.",
        ]
    }

    /// `-RMCPasteFixture` fills the paste box once per launch; `-RMCScreen review` also opens Review. Debug only.
    /// A reply shared from another app (S1): fill the paste box, pick the AI the reply names, and open Review.
    private func openShared(_ text: String) {
        model.sharedReply = nil
        review = nil
        reply = text
        let registry = model.registry
        reading = true
        Task {
            let key = await Task.detached(priority: .userInitiated) { Self.namedAI(in: text, registry: registry) }.value
            if let key { picked = key }
            start()
        }
    }

    /// The known AI a reply names in its own "ai" field, if any.
    nonisolated static func namedAI(in text: String, registry: ServiceRegistry) -> String? {
        let name: String?
        switch ReplyParser.read(text) {
        case .reply(let parsed): name = parsed.ai
        case .refusal(let ai): name = ai
        case .failure: name = nil
        }
        guard let name else { return nil }
        let key = registry.match(name).key
        return registry.isKnown(key) ? key : nil
    }

    private func fillDebugPaste() {
        #if DEBUG
        guard let text = PasteFixtures.take(model.launch.pasteFixture) else { return }
        reply = text
        if model.launch.screen == "review" { start() }
        #endif
    }

    private func finish(_ prepared: PreparedImport) {
        review = nil
        let result = model.applyImport(prepared)
        var extra: [String] = []
        if let note = result.mismatchNote { extra.append(note) }
        if let skipped = Cleanup.skippedNotice(result.skippedSecrets) { extra.append(skipped) }
        if result.overCap > 0 { extra.append("Only the first \(Cleanup.maxFactsPerImport) facts were added.") }
        reply = ""
        if !result.complete {
            picked = result.aiKey.hasPrefix("other:") ? "other" : result.aiKey
            notices = ["\(result.aiLabel) has more. Type continue in that chat, then paste the next reply here."] + extra
            return
        }
        notices = []
        picked = nil
        otherName = ""
        model.mapFilter = nil
        model.selectedGroupId = nil
        model.tab = .map
        // The first result gets the screen to itself; notes about the paste follow as a toast.
        model.sheet = .reveal(aiKey: result.aiKey)
        if !extra.isEmpty {
            model.showToast(Toast(message: "Added \(result.factCount) \(result.factCount == 1 ? "fact" : "facts") from \(result.aiLabel)",
                                  detail: extra.joined(separator: " "), action: .gradeThem), seconds: 6)
        }
    }
}

/// Chips that wrap onto several lines.
struct FlowChips: View {
    var choices: [String]
    var selected: String
    var label: (String) -> String
    var color: (String) -> Color?
    var onSelect: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(choices, id: \.self) { key in
                Chip(title: label(key), color: color(key), selected: key == selected) { onSelect(key) }
                    .accessibilityIdentifier("pick-\(label(key))")
            }
        }
    }
}

/// A simple wrapping layout.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

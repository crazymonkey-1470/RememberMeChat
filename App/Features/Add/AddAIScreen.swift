import SwiftUI
import RMCCore

/// Add an AI (section 8.2): pick the AI, copy the prompt, paste the reply.
struct AddAIScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picked: String?
    @State private var otherName = ""
    @State private var reply = ""
    @State private var copied = false
    @State private var showPrompt = false
    @State private var error: String?
    @State private var notices: [String] = []
    @State private var pending: PreparedImport?
    @State private var confirmReplace = false
    @State private var confirmClearSample = false
    @FocusState private var editorFocused: Bool

    private let choices = ["chatgpt", "claude", "gemini", "grok", "copilot", "other"]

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
                Wordmark()
                H1("Add an AI")

                step(1, "Which AI?") {
                    FlowChips(choices: choices, selected: pickedKey, label: { $0 == "other" ? "Other" : model.registry.label(for: $0) },
                              color: { $0 == "other" ? nil : Tok.ai($0) }) { key in
                        picked = key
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
                    if pickedKey != "other", let url = URL(string: model.registry.info(for: pickedKey).website) {
                        Link("Open \(aiLabel)", destination: url)
                            .buttonStyle(.secondary)
                    }
                    MetaText("Open a new chat in \(aiLabel), paste it, and send. Use a personal account, not a work one.")
                    DisclosureGroup(isExpanded: $showPrompt) {
                        Text(Prompts.master)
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
                    Button("Add to my map") { start() }
                        .buttonStyle(.primary)
                        .disabled(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("addToMap")
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tok.ground.ignoresSafeArea())
        .alert("Replace what \(pending?.aiLabel ?? aiLabel) told you before? Your grades stay.", isPresented: $confirmReplace) {
            Button("Replace", role: .destructive) { if let p = pending { finish(p) } }
            Button("Cancel", role: .cancel) { pending = nil }
        }
        .alert("Clear the sample person?", isPresented: $confirmClearSample) {
            Button("Clear sample", role: .destructive) {
                model.clearSample()
                model.tab = .add
                start()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The sample is removed before your own AI is added, so the two never mix.")
        }
    }

    @ViewBuilder
    private func step<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(number)").font(Typo.metaMedium).foregroundStyle(Tok.onHeading)
                    .frame(width: 22, height: 22).background(Circle().fill(Tok.heading))
                    .accessibilityHidden(true)
                H2(title)
            }
            content()
        }
    }

    private func copyPrompt() {
        Clipboard.copy(Prompts.master, sensitive: false)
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
        do {
            let prepared = try Importer.prepare(reply, pickedKey: identity.key, pickedLabel: identity.label)
            if model.vault.importPlan(for: prepared.aiKey) == .replace {
                pending = prepared
                confirmReplace = true
            } else {
                finish(prepared)
            }
        } catch let e {
            error = message(for: e, ai: identity.label)
        }
    }

    private func message(for failure: any Error, ai: String) -> String {
        switch failure as? ParseError {
        case .noJSON?: return "That doesn't look like the reply. Copy the whole code block from \(ai) and paste it here."
        case .zeroFacts?: return "\(ai) didn't list anything. Check that memory is on in \(ai)'s settings, or tell it a few things about yourself and try again."
        default: return "Part of the reply is missing or broken. Copy the whole code block again."
        }
    }

    private func finish(_ prepared: PreparedImport) {
        pending = nil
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
        model.showToast(Toast(message: "Added \(result.factCount) \(result.factCount == 1 ? "fact" : "facts") from \(result.aiLabel)",
                              detail: extra.isEmpty ? nil : extra.joined(separator: " "), action: .gradeThem), seconds: 6)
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

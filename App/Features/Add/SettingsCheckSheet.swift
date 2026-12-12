import SwiftUI
import RMCCore

/// Whether an AI's settings can be checked: a known AI with a memory screen to point to.
enum SettingsCheck {
    @MainActor
    static func canCheck(_ aiKey: String, model: AppModel) -> Bool {
        model.registry.isKnown(aiKey) && !model.registry.info(for: aiKey).controls.memory.isEmpty
    }
}

/// "Check its settings" (Stage 1): where to find the AI's memory screen, then paste what it shows.
/// Facts it reported but its screen doesn't show are the third number.
struct SettingsCheckSheet: View {
    var aiKey: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var paste = ""
    @State private var error: String?
    @State private var checked = false
    /// True while the paste is being read off the main thread.
    @State private var reading = false
    @FocusState private var editorFocused: Bool

    var body: some View {
        let info = model.registry.info(for: aiKey)
        let label = model.vault.label(for: aiKey)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Check \(label)'s settings") { dismiss() }
                if checked {
                    result(label: label)
                } else {
                    BodyText("\(label) told you \(Plural.count(reported, "thing")) when you asked. Its own memory screen may show fewer. Here's how to compare.")

                    numbered(1, "Open its memory screen") {
                        Text(info.controls.memory)
                            .font(Typo.bodyMedium)
                            .foregroundStyle(Tok.heading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("settingsPath")
                        MetaText("Can't find it? Search \(label)'s settings for \u{201C}Memory\u{201D}. Menus change often. Checked \(VerifiedDate.text(model.registry.lastVerified)).")
                        if !info.website.isEmpty {
                            let links = AppLinks.open(aiKey, website: info.website)
                            Button("Open \(label)") {
                                Task { await AppOpener.open(links) }
                            }
                            .buttonStyle(.secondary)
                            .accessibilityIdentifier("openAISettings")
                            MetaText(Self.openHelp(links, label: label))
                                .accessibilityIdentifier("openAISettingsHelp")
                        }
                    }

                    numbered(2, "Copy everything it lists") {
                        MetaText("Select the memories on that screen and copy them. Extra words like \u{201C}Manage\u{201D} or \u{201C}Delete\u{201D} are skipped for you.")
                    }

                    numbered(3, "Paste it here") {
                        PasteButton(payloadType: String.self) { strings in
                            let text = strings.joined(separator: "\n")
                            Task { @MainActor in paste = text; error = nil }
                        }
                        .buttonBorderShape(.capsule)
                        .labelStyle(.titleAndIcon)
                        .tint(Tok.surface)
                        TextEditor(text: $paste)
                            .font(Typo.mono)
                            .foregroundStyle(Tok.text)
                            .scrollContentBackground(.hidden)
                            .padding(12)
                            .frame(minHeight: 140)
                            .focused($editorFocused)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Tok.ground))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(error == nil ? Tok.pillBorder : Tok.danger))
                            .accessibilityLabel("Paste what \(label)'s settings show")
                            .accessibilityIdentifier("settingsEditor")
                        if let error {
                            Text(error).font(Typo.meta).foregroundStyle(Tok.danger).fixedSize(horizontal: false, vertical: true)
                        }
                        Button(reading ? "Reading…" : "Compare") { compare(label: label) }
                            .buttonStyle(.primary)
                            .disabled(reading || paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("compareSettings")
                    }
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Facts this AI reported when asked.
    private var reported: Int {
        let asked = Set(model.vault.imports.filter { $0.aiKey == aiKey && $0.origin == .asked }.map(\.id))
        return model.vault.facts.values.filter { !$0.deleted && $0.sources.contains { asked.contains($0.importId) } }.count
    }

    @ViewBuilder
    private func result(label: String) -> some View {
        let missing = model.vault.notInSettings(aiKey: aiKey)
        VStack(alignment: .leading, spacing: 6) {
            Text("\(missing.count)")
                .font(Typo.cardGrotesk(240))
                .foregroundStyle(Tok.heading)
                .accessibilityIdentifier("notInSettingsCount")
            BodyText(missing.count == 1
                     ? "thing \(label) told you isn't on its memory screen."
                     : "things \(label) told you aren't on its memory screen.")
        }
        .accessibilityElement(children: .combine)
        MetaText("That doesn't mean they're hidden. The memory screen lists saved memories, and an AI can also use your past chats. A fact worded very differently can end up counted here too.")
        if !missing.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("Not on its memory screen", icon: "exclamationmark.circle")
                ForEach(missing) { fact in
                    Text(fact.text).font(Typo.body).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                }
            }
            .card()
        }
        Button("Share my results") { model.sheet = .resultsCard }
            .buttonStyle(.primary)
            .accessibilityIdentifier("shareAfterSettings")
        Button("Done") { dismiss() }.buttonStyle(.secondary)
    }

    /// Where "Open" goes, as it really happens: the app first, its website, or Muse's App Store page.
    static func openHelp(_ links: AppLinks, label: String) -> String {
        if links.webIsAppStore { return "Opens \(label) in the App Store. Tap Open there if it's on this iPhone. Then follow the path above." }
        return links.app.isEmpty ? "Opens \(label)'s website. Then follow the path above."
                                 : "Tries the \(label) app first, then its website. Then follow the path above."
    }

    @ViewBuilder
    private func numbered<Content: View>(_ n: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(n)").font(Typo.metaMedium).foregroundStyle(Tok.onHeading)
                    .frame(width: 22, height: 22).background(Circle().fill(Tok.heading))
                    .accessibilityHidden(true)
                H2(title)
            }
            content()
        }
    }

    private func compare(label: String) {
        editorFocused = false
        error = nil
        let text = paste, key = aiKey
        reading = true
        Task {
            // Read off the main thread; a paste over the limit is refused before it's read.
            let result = await Task.detached(priority: .userInitiated) { () -> Result<PreparedImport, ParseError> in
                do throws(ParseError) { return .success(try SettingsPaste.prepare(text, aiKey: key, aiLabel: label)) } catch { return .failure(error) }
            }.value
            reading = false
            switch result {
            case .success(let prepared):
                _ = model.applyImport(prepared)
                withAnimation { checked = true }
            case .failure(.tooLong):
                self.error = "That paste is too long to be a list of memories (the limit is about 3.9 MB). Copy only the memories from \(label)'s memory screen."
            case .failure:
                self.error = "That doesn't look like a list of memories. Copy the memories from \(label)'s memory screen and paste them here."
            }
        }
    }
}

extension Plural {
    /// "1 thing", "3 things" for any noun that takes an s.
    static func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }
}

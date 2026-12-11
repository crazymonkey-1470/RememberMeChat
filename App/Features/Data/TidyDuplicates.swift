import SwiftUI
import RMCCore

/// "Tidy up duplicates" (M8): copy the merge prompt, paste the AI's grouping, merge, undo.
struct TidyDuplicatesSection: View {
    @Environment(AppModel.self) private var model
    @State private var expanded = false
    @State private var list: MergeList?
    @State private var reply = ""
    @State private var copied = false
    @State private var message: String?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.on.square").font(Typo.bodyMedium).foregroundStyle(Tok.muted).accessibilityHidden(true)
                    Text("Tidy up duplicates").font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 12)).foregroundStyle(Tok.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tidyDuplicates")

            if expanded {
                MetaText("Different AIs often say the same thing in different words. Copy this prompt into any AI, paste its reply here, and What AI Knows merges the facts it grouped. Nothing changes until you tap Merge, and you can undo it until you next change a fact or a grade.")
                let leftOut = model.vault.sensitiveLeftOutOfMerge
                if leftOut > 0 {
                    // The prompt goes to an AI, so sensitive facts stay out of it (Codex audit, Dec 11).
                    MetaText("The prompt leaves out \(Plural.things(leftOut)) about health, money, where you live, how to reach you, people, beliefs or legal matters. Those aren't merged.")
                        .accessibilityIdentifier("tidySensitiveNote")
                }
                Button(copied ? "Copied" : "Copy the prompt") {
                    let current = model.vault.mergeList()
                    list = current
                    Clipboard.copy(Prompts.merge(lines: current.lines), sensitive: true)
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                }
                .buttonStyle(.secondary)
                .disabled(model.vault.visibleFacts.count < 2)
                ZStack(alignment: .topLeading) {
                    if reply.isEmpty {
                        Text("Paste the reply here").font(Typo.body).foregroundStyle(Tok.muted)
                            .padding(.horizontal, 17).padding(.vertical, 20).allowsHitTesting(false)
                    }
                    TextEditor(text: $reply)
                        .font(Typo.mono)
                        .foregroundStyle(Tok.text)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 110)
                        .accessibilityLabel("Paste the reply here")
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Tok.ground))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(error == nil ? Tok.pillBorder : Tok.danger))
                if let error { MetaText(error, color: Tok.danger) }
                Button("Merge") { merge() }
                    .buttonStyle(.primary)
                    .disabled(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || list == nil)
                if list == nil { MetaText("Copy the prompt first, so the IDs in the reply match your facts.") }
                if let message { MetaText(message) }
                if model.vault.canUndoMerge {
                    Button("Undo the last merge") {
                        model.undoMerge()
                        message = "Merge undone."
                    }
                    .buttonStyle(.textLink)
                }
            }
        }
        .card()
    }

    private func merge() {
        guard let list else { return }
        error = nil
        do {
            let result = try model.applyMerge(reply: reply, list: list)
            reply = ""
            var parts: [String] = []
            if result.merged == 0 {
                parts.append("No duplicates to merge.")
            } else {
                parts.append("Merged \(result.merged) \(result.merged == 1 ? "duplicate" : "duplicates") into \(result.groups) \(result.groups == 1 ? "fact" : "facts").")
            }
            if result.skippedConflicts > 0 {
                parts.append("Left \(result.skippedConflicts) \(result.skippedConflicts == 1 ? "group" : "groups") alone because you graded them differently.")
            }
            message = parts.joined(separator: " ")
            self.list = nil
        } catch let failure {
            error = (failure as? MergeError)?.message ?? MergeError.broken.message
        }
    }
}

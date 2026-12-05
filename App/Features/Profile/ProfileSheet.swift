import SwiftUI
import RMCCore

/// Copy my profile (section 8.7).
struct ProfileSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var includeGuesses = false
    @State private var includeSensitive = false
    @State private var copied = false

    var body: some View {
        let text = model.vault.profileText(options: ProfileOptions(includeGuesses: includeGuesses, includeSensitive: includeSensitive), date: Date())
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "Copy my profile") { dismiss() }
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
                .card()
                Toggle("Include guesses I haven't graded", isOn: $includeGuesses)
                    .font(Typo.body).foregroundStyle(Tok.text)
                Toggle("Include people, health and values", isOn: $includeSensitive)
                    .font(Typo.body).foregroundStyle(Tok.text)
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
                MetaText("Paste it into a new chat or your AI's custom instructions.")
            }
            .padding(20)
        }
    }
}

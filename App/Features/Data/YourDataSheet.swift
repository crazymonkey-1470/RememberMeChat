import SwiftUI
import UniformTypeIdentifiers
@preconcurrency import LocalAuthentication
import RMCCore

enum AppInfo {
    static let repoURL = URL(string: "https://github.com/crazymonkey-1470/RememberMeChat")!
    /// The public site's privacy page (GitHub Pages).
    static let privacyPolicyURL = URL(string: "https://whataiknows.app/privacy/")!
    static let supportURL = URL(string: "https://whataiknows.app/support/")!
    static let supportEmail = "support@whataiknows.app"
    static let copyright = "© 2026 The What AI Knows authors"

    /// "Not affiliated with OpenAI, Anthropic, … or Meta.", from the company names in services.json.
    static var notAffiliated: String {
        let names = ServiceRegistry.shared.known.map(\.company).filter { !$0.isEmpty }
        guard let last = names.last else { return "" }
        let list = names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " or " + last
        return "Not affiliated with \(list)."
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}

/// A file the person saves with the system file exporter.
struct ExportFile: FileDocument {
    static let markdown = UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText
    static var readableContentTypes: [UTType] { [.json, .plainText] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Your data (section 8.8): where the data lives, backups, exports, settings, delete, about.
struct YourDataSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum ExportKind { case backup, markdown }

    @State private var exportKind: ExportKind?
    @State private var exportFile: ExportFile?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingRestore: Vault?
    @State private var confirmRestore = false
    @State private var confirmDelete = false
    @State private var deleteFailed = false
    @State private var message: String?
    @State private var checkupNote: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SheetHeader(title: "Your data") { dismiss() }
                    VStack(alignment: .leading, spacing: 8) {
                        BodyText("Your data stays on this iPhone. What AI Knows has no internet code, so it can't send your data anywhere on its own.")
                            .accessibilityIdentifier("dataLead")
                        MetaText("Check it yourself: Settings › Privacy & Security › App Privacy Report.")
                    }

                    // Backup
                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel("Backup", icon: "externaldrive")
                        Button { export(.backup) } label: { IconLabel("Export backup", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.primary)
                            .accessibilityIdentifier("exportBackup")
                        MetaText(model.vault.settings.lastBackupAt.map { "Last backup: \(DateText.long($0))" } ?? "Never backed up")
                        Button { showImporter = true } label: { IconLabel("Restore from backup", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(.secondary)
                            .accessibilityIdentifier("restoreBackup")
                        if let error = model.restoreError {
                            MetaText(error, color: Tok.danger)
                        }
                        Button { export(.markdown) } label: { IconLabel("Export as Markdown", systemImage: "doc.text") }
                            .buttonStyle(.secondary)
                        if let message { MetaText(message) }
                    }
                    .card()

                    // Settings
                    VStack(alignment: .leading, spacing: 4) {
                        SectionLabel("Settings", icon: "gearshape")
                        // Light mode (Dec 11): follows the iPhone unless Light or Dark is picked here.
                        Text("Appearance").font(Typo.body).foregroundStyle(Tok.text)
                            .accessibilityAddTraits(.isHeader)
                        FlowChips(choices: ["system", "light", "dark"], selected: model.vault.settings.appearance ?? "system",
                                  label: { ["system": "Match iPhone", "light": "Light", "dark": "Dark"][$0] ?? $0 },
                                  color: { _ in nil }) { key in
                            model.mutate { $0.settings.appearance = key == "system" ? nil : key }
                        }
                        .padding(.vertical, 4)
                        MetaText("Match iPhone follows your iPhone's Light or Dark setting.")
                            .padding(.bottom, 8)
                        Toggle("Motion", isOn: Binding(
                            get: { model.vault.settings.motion && !reduceMotion },
                            set: { value in model.mutate { $0.settings.motion = value } }))
                            .disabled(reduceMotion)
                        if reduceMotion { MetaText("Off because your iPhone is set to reduce motion.") }
                        Toggle("Monthly check-up reminder", isOn: Binding(
                            get: { model.vault.settings.checkupReminder == true },
                            set: { value in
                                Task { @MainActor in
                                    let ok = await model.setCheckup(value)
                                    checkupNote = ok || !value ? nil : "Reminders are off for What AI Knows. Turn them on in Settings."
                                }
                            }))
                            .accessibilityIdentifier("checkupToggle")
                        MetaText(checkupNote ?? "A month after your latest reply, a reminder to ask your AIs again and see what changed. It never shows what an AI knows.")
                        Toggle("Lock with Face ID", isOn: Binding(
                            get: { model.vault.settings.appLock },
                            set: { value in setLock(value) }))
                        Toggle("Include in iPhone backups", isOn: Binding(
                            get: { model.vault.settings.includeInBackups },
                            set: { value in
                                model.mutate { $0.settings.includeInBackups = value }
                                model.saveNow()
                            }))
                        MetaText("Your iPhone or iCloud backup includes this data unless you turn this off.")
                        Toggle("Remember my name and email for requests", isOn: Binding(
                            get: { model.vault.settings.rememberIdentity },
                            set: { value in
                                model.mutate { vault in
                                    vault.settings.rememberIdentity = value
                                    if !value {
                                        vault.settings.name = nil
                                        vault.settings.emails = [:]
                                    }
                                }
                            }))
                    }
                    .card()

                    TidyDuplicatesSection()
                        .id("tidy")

                    Button(role: .destructive) { confirmDelete = true } label: { IconLabel("Delete everything", systemImage: "trash") }
                        .buttonStyle(.secondary)
                        .foregroundStyle(Tok.danger)
                        .accessibilityIdentifier("deleteEverything")

                    // About
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("About", icon: "info.circle")
                        MetaText("What AI Knows \(AppInfo.version) · \(AppInfo.copyright)")
                        // The link style puts the 44 pt frame on the label, so the whole row is tappable.
                        Link("Open source under the MIT license", destination: AppInfo.repoURL)
                            .buttonStyle(.textLink)
                        Link("Privacy policy", destination: AppInfo.privacyPolicyURL)
                            .buttonStyle(.textLink)
                        Link("Help and support", destination: AppInfo.supportURL)
                            .buttonStyle(.textLink)
                        MetaText("Questions? \(AppInfo.supportEmail)")
                        MetaText("\(AppInfo.notAffiliated) Not legal advice.")
                    }
                    .card()

                    TroubleshootingSection()
                        .id("troubleshooting")
                }
                .padding(20)
            }
            .task {
                // The tidy-up nudge opens Your data at Tidy up duplicates.
                if let target = model.dataScrollTarget {
                    model.dataScrollTarget = nil
                    try? await Task.sleep(for: .milliseconds(400))
                    withAnimation { proxy.scrollTo(target, anchor: .top) }
                    return
                }
                // Screenshot 18 opens Your data scrolled down to Troubleshooting.
                guard model.launch.screen == "about" else { return }
                try? await Task.sleep(for: .milliseconds(400))
                proxy.scrollTo("troubleshooting", anchor: .bottom)
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportFile,
                      contentType: exportKind == .markdown ? ExportFile.markdown : .json,
                      defaultFilename: defaultFilename) { result in
            if case .success = result {
                if exportKind == .backup {
                    model.markBackedUp()
                    message = "Backup saved."
                } else {
                    message = "Markdown saved."
                }
            }
            exportFile = nil
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .data]) { result in
            readBackup(result)
        }
        .alert("Replace everything on this iPhone with this backup?", isPresented: $confirmRestore) {
            Button("Replace", role: .destructive) {
                if let vault = pendingRestore {
                    model.restore(vault)
                    model.restoreError = nil
                    dismiss()
                }
                pendingRestore = nil
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        }
        .alert("Delete everything?", isPresented: $confirmDelete) {
            Button("Delete everything", role: .destructive) {
                if model.deleteEverything() { dismiss() } else { deleteFailed = true }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your map, grades and requests from this iPhone. It doesn't delete anything an AI company keeps.")
        }
        .alert("Not everything was deleted", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.deleteProblem ?? "")
        }
    }

    private var defaultFilename: String {
        switch exportKind {
        case .markdown: return Backup.markdownFileName(date: Date())
        default: return Backup.fileName(date: Date())
        }
    }

    private func export(_ kind: ExportKind) {
        message = nil
        do {
            switch kind {
            case .backup: exportFile = ExportFile(data: try model.backupData())
            case .markdown: exportFile = ExportFile(data: Data(model.vault.markdownExport(date: Date()).utf8))
            }
            exportKind = kind
            showExporter = true
        } catch {
            message = "The backup couldn't be made. Try again."
        }
    }

    private func readBackup(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = try Backup.decode(data)
            model.restoreError = nil
            confirmRestore = true
        } catch {
            model.restoreError = BackupError.message
        }
    }

    private func setLock(_ on: Bool) {
        guard on else {
            model.mutate { $0.settings.appLock = false }
            return
        }
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            model.mutate { $0.settings.appLock = true }
            message = nil
        } else {
            message = "Set a passcode on this iPhone first, then turn this on."
        }
    }
}

import SwiftUI
@preconcurrency import MessageUI
import RMCCore

/// New privacy request (section 8.11): details, preview, send, and "Did you send it?".
struct RequestComposeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    var seed: RequestSeed

    private enum Stage { case details, preview, confirm, sent }

    @State private var stage: Stage = .details
    @State private var aiKey = ""
    @State private var kinds: Set<RequestKind> = []
    @State private var factKeys: Set<String> = []
    @State private var name = ""
    @State private var email = ""
    @State private var jurisdictionId: String?
    @State private var stateName: String?
    @State private var countryName: String?
    @State private var subject = ""
    @State private var letterBody = ""
    @State private var requestId = UUID().uuidString
    @State private var createdAt = Date()
    @State private var sentDate = Date()
    @State private var showMail = false
    @State private var copied = false
    @State private var reminderNote: String?
    @State private var mailNote: String?
    @State private var started = false
    @State private var factQuery = ""
    @State private var showAllFacts = false
    /// The facts already ticked when this company's list opened (ones marked wrong, on the Forget list, or sent from
    /// another page). They're listed first and never folded away. The order doesn't change as you tick, so rows don't
    /// jump.
    @State private var leadingFacts: Set<String> = []
    /// The letter as the app last wrote it, to tell the person's edits from it. Empty for a reopened draft, so its
    /// words count as the person's.
    @State private var written = RequestLetter(subject: "", body: "")
    /// A letter from new choices, held back because the person had edited the one on screen.
    @State private var rewrite: RequestLetter?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(title: title) { dismiss() }
                switch stage {
                case .details: details
                case .preview: preview
                case .confirm: confirm
                case .sent: sent
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: start)
        .sheet(isPresented: $showMail) {
            if case .email(let address) = channel {
                MailComposer(to: address, subject: subject, body: letterBody) { didSend in
                    showMail = false
                    if didSend { stage = .confirm }
                }
                .ignoresSafeArea()
            }
        }
    }

    private var title: String {
        switch stage {
        case .details: return "New privacy request"
        case .preview: return "Preview"
        case .confirm: return "Did you send it?"
        case .sent: return "Request sent"
        }
    }

    private var info: ServiceInfo { model.registry.isKnown(aiKey) ? model.registry.info(for: aiKey) : model.registry.other }
    private var product: String { model.vault.label(for: aiKey) }
    private var company: String { model.vault.company(for: aiKey) }
    private var channel: RequestChannel { RequestText.channel(for: aiKey) }
    private var jurisdiction: ResolvedJurisdiction { model.jurisdictions.resolve(id: jurisdictionId, state: stateName, country: countryName) }

    // MARK: Setup

    private func start() {
        guard !started else { return }
        started = true
        let settings = model.vault.settings
        aiKey = seed.aiKey
        kinds = seed.kinds
        jurisdictionId = settings.jurisdictionId
        stateName = settings.stateName
        countryName = settings.countryName
        if settings.rememberIdentity {
            name = settings.name ?? ""
            email = settings.emails[seed.aiKey] ?? ""
        }
        // A saved draft reopens as it was saved: same id, same words. Nothing is written until the person acts.
        if let id = seed.draftId, let draft = model.request(id) {
            requestId = draft.id
            createdAt = draft.createdAt
            aiKey = draft.aiKey
            kinds = draft.kinds
            factKeys = Set(draft.factKeys)
            leadingFacts = factKeys
            jurisdictionId = draft.jurisdictionId
            stateName = draft.stateName
            countryName = draft.countryName
            subject = draft.subject
            letterBody = draft.body
            stage = .preview
            return
        }
        factKeys = defaultFacts(for: aiKey).union(seed.factKeys)
        leadingFacts = factKeys
        if seed.startAtPreview { goToPreview() }
    }

    struct OfferedFact: Identifiable {
        var key: String
        var text: String
        var wrong: Bool
        /// The fact's topic, so a search for "health" finds health facts. Nil for a Forget-list item no AI reports now.
        var topic: String?
        var id: String { key }
    }

    /// Facts this AI reported plus Forget-list items for it.
    private func offeredFacts(for ai: String) -> [OfferedFact] {
        let vault = model.vault
        var out = vault.facts(reportedBy: ai).map {
            // In the AI's own words, as the letter quotes them.
            OfferedFact(key: $0.key, text: vault.reportedText(of: $0, by: ai), wrong: vault.isWrong($0.key), topic: $0.category.title)
        }
        let seen = Set(out.map(\.key))
        for entry in vault.forgetList() where !seen.contains(entry.key) && entry.asks.contains(where: { $0.aiKey == ai }) {
            out.append(OfferedFact(key: entry.key, text: entry.text, wrong: vault.isWrong(entry.key)))
        }
        return out
    }

    private func defaultFacts(for ai: String) -> Set<String> {
        let forget = Set(model.vault.forgetList().filter { $0.asks.contains { $0.aiKey == ai } }.map(\.key))
        return Set(offeredFacts(for: ai).filter { $0.wrong || forget.contains($0.key) }.map(\.key))
    }

    // MARK: 1–4 Details

    @ViewBuilder
    private var details: some View {
        let companies = model.vault.importedAIs + model.registry.known.map(\.key).filter { !model.vault.importedAIs.contains($0) }
        step(1, "Company") {
            FlowChips(choices: companies, selected: aiKey, label: { model.vault.label(for: $0) }, color: { Tok.ai($0) }) { key in
                aiKey = key
                factKeys = defaultFacts(for: key)
                leadingFacts = factKeys
                factQuery = ""
                showAllFacts = false
                // Another company's account email never carries over to this one (Codex audit, Dec 11).
                email = model.vault.settings.rememberIdentity ? (model.vault.settings.emails[key] ?? "") : ""
            }
            MetaText("\(product) · \(company)")
        }

        step(2, "What do you want?") {
            kindToggle("Show me what you have", .access)
            // The switch says what the letter will ask: only the chosen facts, or everything (Codex audit, Dec 11).
            kindToggle(factKeys.isEmpty ? "Delete all my data" : "Delete the chosen facts", .delete)
                .accessibilityIdentifier("deleteToggle")
            if kinds.contains(.delete) {
                MetaText(factKeys.isEmpty
                         ? "Asks \(company) to delete your conversations, saved memories and other data. To delete only certain facts, choose them in step 3."
                         : "Asks \(company) to delete only the facts you chose in step 3, not your account or other conversations.",
                         color: factKeys.isEmpty ? Tok.text : Tok.muted)
                    .accessibilityIdentifier("deleteScope")
            }
            kindToggle("Stop training on my data", .noTraining)
            kindToggle("Stop stating these facts about me", .suppress)
                .disabled(factKeys.isEmpty)
                .opacity(factKeys.isEmpty ? 0.45 : 1)
        }

        let offered = ordered(offeredFacts(for: aiKey))
        step(3, "Which facts?") {
            MetaText("Optional. Only facts \(product) reported are listed, so you never tell one company what another knows.")
            if offered.isEmpty {
                MetaText("\(product) hasn't reported anything yet.")
            } else {
                factPicker(offered)
            }
        }

        step(4, "Your details") {
            field("Your name", text: $name, content: .name)
            field("The email on your \(product) account", text: $email, content: .emailAddress)
            JurisdictionPicker(id: jurisdictionId, state: stateName, country: countryName) { id, state, country in
                jurisdictionId = id
                stateName = state
                countryName = country
            }
            MetaText(model.vault.settings.rememberIdentity
                     ? "Remembered on this iPhone for your next request."
                     : "Not remembered. Turn on \u{201C}Remember my name and email\u{201D} in Your data to keep them.")
        }

        Button("Preview") { goToPreview() }
            .buttonStyle(.primary)
            .disabled(kinds.isEmpty)
            .accessibilityIdentifier("previewRequest")
    }

    /// How many facts show before "Show all", when there are enough to fold.
    static let foldedRows = 5

    /// The facts already ticked when the list opened come first; the rest keep the AI's order.
    private func ordered(_ facts: [OfferedFact]) -> [OfferedFact] {
        facts.filter { leadingFacts.contains($0.key) } + facts.filter { !leadingFacts.contains($0.key) }
    }

    /// Rows shown while folded: the first five, or all the facts ticked when the list opened if there are more. Every
    /// row shows when folding would hide only one.
    private func foldedCount(_ offered: [OfferedFact]) -> Int {
        let count = max(Self.foldedRows, offered.filter { leadingFacts.contains($0.key) }.count)
        return offered.count - count <= 1 ? offered.count : count
    }

    /// The facts to choose from, folded to a few rows with a search box (Andrew, Dec 10: with a long list you scrolled
    /// forever to find the one thing you wanted forgotten). A search looks through every fact, folded or not.
    @ViewBuilder
    private func factPicker(_ offered: [OfferedFact]) -> some View {
        let searching = !SearchText.words(factQuery).isEmpty
        let folded = foldedCount(offered)
        let shown = searching
            ? offered.filter { SearchText.matches(factQuery, [$0.text, $0.topic ?? ""].joined(separator: " ")) }
            : (showAllFacts ? offered : Array(offered.prefix(folded)))
        let chosen = offered.filter { factKeys.contains($0.key) }.count
        MetaText(chosen == 0 ? "None chosen · \(Plural.things(offered.count)) to choose from" : "\(chosen) of \(offered.count) chosen")
            .accessibilityIdentifier("requestFactCount")
        // By the whole list, not the folded part: with most facts already chosen, nothing folds, but a long list
        // still needs a search (Codex audit, Dec 11).
        if offered.count > Self.foldedRows || searching {
            SearchField(prompt: "Search \(product)'s facts", text: $factQuery, identifier: "requestFactSearch")
        }
        VStack(spacing: 0) {
            ForEach(shown) { fact in
                CheckRow(title: fact.text, subtitle: fact.wrong ? "You said: wrong" : nil, checked: factKeys.contains(fact.key)) {
                    if factKeys.contains(fact.key) { factKeys.remove(fact.key) } else { factKeys.insert(fact.key) }
                    if factKeys.isEmpty { kinds.remove(.suppress) }
                }
                .accessibilityIdentifier("requestFact")
            }
        }
        if searching && shown.isEmpty {
            MetaText("Nothing matches. Try one word.")
        }
        if !searching && offered.count > folded {
            let hidden = offered.dropFirst(folded).filter { factKeys.contains($0.key) }.count
            Button(showAllFacts ? "Show fewer"
                   : "Show all \(offered.count)" + (hidden > 0 ? " · \(hidden) more chosen" : "")) {
                showAllFacts.toggle()
            }
            .buttonStyle(.textLink)
            .accessibilityIdentifier("requestFactsShowAll")
        }
    }

    private func kindToggle(_ title: String, _ kind: RequestKind) -> some View {
        Toggle(title, isOn: Binding(get: { kinds.contains(kind) }, set: { on in
            if on { kinds.insert(kind) } else { kinds.remove(kind) }
        }))
    }

    private func field(_ title: String, text: Binding<String>, content: UITextContentType) -> some View {
        TextField("", text: text, prompt: Text(title).foregroundStyle(Tok.muted))
            .font(Typo.body)
            .foregroundStyle(Tok.text)
            .textContentType(content)
            .textInputAutocapitalization(content == .emailAddress ? .never : .words)
            .keyboardType(content == .emailAddress ? .emailAddress : .default)
            .autocorrectionDisabled()
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Tok.ground))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
            .accessibilityLabel(title)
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

    private func goToPreview() {
        if factKeys.isEmpty { kinds.remove(.suppress) }
        if kinds.isEmpty { kinds = [.access] }
        let keys = offeredFacts(for: aiKey).map(\.key).filter { factKeys.contains($0) }
        let letter = RequestText.letter(vault: model.vault, aiKey: aiKey, kinds: kinds, jurisdiction: jurisdiction,
                                        name: name, email: email, factKeys: keys)
        // Going back and coming here again never writes over the person's edits (Codex audit, Dec 11). The new
        // letter waits behind "Rewrite it from my choices".
        let edited = !letterBody.isEmpty && (subject != written.subject || letterBody != written.body)
        if edited {
            rewrite = letter.subject == subject && letter.body == letterBody ? nil : letter
        } else {
            use(letter)
        }
        rememberDetails()
        saveDraft()
        stage = .preview
    }

    private func use(_ letter: RequestLetter) {
        subject = letter.subject
        letterBody = letter.body
        written = letter
        rewrite = nil
    }

    private func rememberDetails() {
        guard model.vault.settings.rememberIdentity else { return }
        let ai = aiKey, n = name, e = email, j = jurisdictionId, s = stateName, c = countryName
        model.mutate { vault in
            vault.settings.name = n.isEmpty ? nil : n
            if !e.isEmpty { vault.settings.emails[ai] = e }
            vault.settings.jurisdictionId = j
            vault.settings.stateName = s
            vault.settings.countryName = c
        }
    }

    private func currentRequest() -> PrivacyRequest {
        var request = model.request(requestId) ?? PrivacyRequest(
            id: requestId, aiKey: aiKey, kinds: kinds, jurisdictionId: jurisdiction.chosen.id,
            subject: subject, body: letterBody, channel: channel, createdAt: createdAt,
            events: [RequestEvent(at: createdAt, kind: .drafted)])
        request.aiKey = aiKey
        request.kinds = kinds
        request.jurisdictionId = jurisdiction.chosen.id
        request.stateName = stateName
        request.countryName = countryName
        request.factKeys = offeredFacts(for: aiKey).map(\.key).filter { factKeys.contains($0) }
        request.subject = subject
        request.body = letterBody
        request.channel = channel
        return request
    }

    private func saveDraft() { model.upsertRequest(currentRequest()) }

    // MARK: 5–6 Preview and send

    @ViewBuilder
    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch channel {
            case .email(let address): MetaText("To: \(address)").accessibilityIdentifier("requestTo")
            case .form: MetaText("Send it with \(company)'s privacy form.")
            case .manual: MetaText("Send it to \(company)'s privacy team.")
            }
            TextField("", text: $subject, prompt: Text("Subject").foregroundStyle(Tok.muted), axis: .vertical)
                .font(Typo.bodyMedium)
                .foregroundStyle(Tok.text)
                .accessibilityLabel("Subject")
                .accessibilityIdentifier("requestSubject")
            RowDivider()
            TextEditor(text: $letterBody)
                .font(Typo.row)
                .foregroundStyle(Tok.text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 360)
                .accessibilityLabel("Request text")
                .accessibilityIdentifier("requestBody")
        }
        .card()
        if let rewrite {
            MetaText("Your edits are kept, so the letter doesn't show the choices you just changed.", color: Tok.text)
                .accessibilityIdentifier("keptEdits")
            Button("Rewrite it from my choices") {
                use(rewrite)
                saveDraft()
            }
            .buttonStyle(.textLink)
            .accessibilityIdentifier("rewriteLetter")
        }
        MetaText("This isn't legal advice. Edit anything you like.")

        switch channel {
        case .email(let address):
            Button("Send email") { sendEmail(address) }
                .buttonStyle(.primary)
                .accessibilityIdentifier("sendEmail")
            if let mailNote { MetaText(mailNote, color: Tok.text).accessibilityIdentifier("mailNote") }
            copyButton("Copy")
        case .form(let portal):
            copyButton("Copy request")
            if let url = URL(string: portal) {
                Button("Open \(company)'s privacy page") {
                    openURL(url)
                    stage = .confirm
                }
                .buttonStyle(.secondary)
            }
            BodyText(info.request.steps, color: Tok.muted)
        case .manual:
            copyButton("Copy request")
            BodyText(info.request.steps, color: Tok.muted)
        }
        Button("Back") {
            saveDraft()
            stage = .details
        }
        .buttonStyle(.textLink)
        .accessibilityIdentifier("previewBack")
    }

    private func copyButton(_ title: String) -> some View {
        Button(copied ? "Copied" : title) {
            saveDraft()
            Clipboard.copy("\(subject)\n\n\(letterBody)", sensitive: true)
            copied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                copied = false
                if stage == .preview { stage = .confirm }
            }
        }
        .buttonStyle(.secondary)
        .accessibilityIdentifier("copyRequest")
    }

    /// Apple Mail's composer when Mail has an account; otherwise a mailto link, which opens the email app the person
    /// chose as default (such as Gmail or Outlook). The app never sends anything itself: the person presses Send.
    private func sendEmail(_ address: String) {
        saveDraft()
        mailNote = nil
        if MFMailComposeViewController.canSendMail() {
            showMail = true
        } else if let url = URL(string: RequestText.mailto(to: address, subject: subject, body: letterBody)) {
            // With no email app at all, nothing opens: say so here rather than asking "Did you send it?".
            openURL(url) { opened in
                if opened {
                    stage = .confirm
                } else {
                    mailNote = "No email app opened. Tap Copy and send it to \(address) from any email."
                }
            }
        } else {
            mailNote = "Couldn't open an email for this. Tap Copy and send it to \(address) from any email."
        }
    }

    // MARK: 7 Confirm

    @ViewBuilder
    private var confirm: some View {
        BodyText("Did you send your request to \(company)?")
        DatePicker("Sent on", selection: $sentDate, in: ...Date(), displayedComponents: .date)
            .font(Typo.body)
            .foregroundStyle(Tok.text)
        Button("Yes, I sent it") { markSent() }
            .buttonStyle(.primary)
            .accessibilityIdentifier("yesSent")
        Button("Not yet") {
            saveDraft()
            dismiss()
        }
        .buttonStyle(.secondary)
        MetaText("Not yet keeps it as a draft in Your requests.")
    }

    private func markSent() {
        var request = currentRequest()
        request.sentAt = sentDate
        request.dueAt = Deadlines.due(sentAt: sentDate, jurisdiction: jurisdiction)
        request.events.removeAll { $0.kind == .sent }
        request.events.append(RequestEvent(at: sentDate, kind: .sent))
        model.upsertRequest(request)
        stage = .sent
    }

    @ViewBuilder
    private var sent: some View {
        if let request = model.request(requestId), let due = request.dueAt {
            BodyText("\(company) should answer by \(DateText.long(due)).")
            Button("Remind me when it's due") {
                let id = request.id
                Task { @MainActor in
                    let ok = await Reminders.scheduleDue(requestId: id, company: company, due: due)
                    reminderNote = ok ? "Reminder set for 9:00 on \(DateText.short(due))." : "Reminders are off for What AI Knows. Turn them on in Settings."
                }
            }
            .buttonStyle(.secondary)
            if let reminderNote { MetaText(reminderNote) }
        }
        Button("Done") {
            model.openPrivacy([.request(requestId)])
            dismiss()
        }
        .buttonStyle(.primary)
    }
}

/// The system mail composer.
struct MailComposer: UIViewControllerRepresentable {
    var to: String
    var subject: String
    var body: String
    var onFinish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([to])
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }

        nonisolated func mailComposeController(_ controller: MFMailComposeViewController,
                                               didFinishWith result: MFMailComposeResult, error: (any Error)?) {
            let sent = result == .sent
            Task { @MainActor in self.onFinish(sent) }
        }
    }
}

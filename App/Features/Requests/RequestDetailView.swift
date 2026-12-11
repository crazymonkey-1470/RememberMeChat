import SwiftUI
import RMCCore

/// Request detail (section 8.14): timeline, replies, appeal, complaint, receipt, notes, delete.
struct RequestDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    var requestId: String

    @State private var showReplies = false
    @State private var extending = false
    @State private var extraDays = 45
    @State private var showAppeal = false
    @State private var confirmDelete = false
    @State private var copiedNote: String?
    @State private var notes = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let request = model.request(requestId) {
                    content(request)
                } else {
                    MetaText("This request was deleted.")
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .onAppear { notes = model.request(requestId)?.notes ?? "" }
    }

    @ViewBuilder
    private func content(_ request: PrivacyRequest) -> some View {
        let now = Date()
        let company = model.vault.company(for: request.aiKey)
        let jurisdiction = model.resolvedJurisdiction(for: request)
        let status = RequestStatus.of(request, now: now)

        VStack(alignment: .leading, spacing: 6) {
            H1(company)
            MetaText(RequestText.kindsLabel(request.kinds))
            Text(status.text())
                .font(Typo.bodyMedium)
                .foregroundStyle(status.isOverdue ? Tok.guessText : Tok.text)
                .accessibilityIdentifier("requestStatus")
        }

        // Timeline
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Timeline", icon: "clock")
            ForEach(Array(request.events.enumerated()), id: \.offset) { _, event in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(Tok.muted).frame(width: 6, height: 6).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(RequestText.eventLabel(event.kind)).font(Typo.row).foregroundStyle(Tok.text)
                        MetaText(DateText.long(event.at) + (event.note.map { " · \($0)" } ?? ""))
                    }
                }
            }
            if let due = request.dueAt, request.answeredAt == nil {
                MetaText("Due \(DateText.long(due))")
            }
        }
        .card()

        if request.sentAt == nil {
            Button("Finish and send") { model.sheet = .request(RequestSeed(draft: request)) }
                .buttonStyle(.primary)
                .accessibilityIdentifier("finishAndSend")
        } else {
            // They replied
            Button("They replied") { showReplies = true }
                .buttonStyle(.primary)
                .accessibilityIdentifier("theyReplied")
                .confirmationDialog("What did they say?", isPresented: $showReplies, titleVisibility: .visible) {
                    Button("Done") { reply(request, .completed) }
                    Button("Partly done") { reply(request, .partlyCompleted) }
                    Button("They said no") { reply(request, .refused) }
                    Button("They asked to confirm it's me") { reply(request, .askedForID) }
                    Button("They need more time") {
                        extraDays = defaultExtraDays(jurisdiction)
                        extending = true
                    }
                }
            if extending {
                VStack(alignment: .leading, spacing: 8) {
                    Stepper("Extra days: \(extraDays)", value: $extraDays, in: 1...120)
                        .font(Typo.body).foregroundStyle(Tok.text)
                    Button("Save new due date") {
                        let useDefault = jurisdiction.rules.deadline.extensionMonths != nil && extraDays == defaultExtraDays(jurisdiction)
                        update(request) { r in
                            let base = r.dueAt ?? Deadlines.due(sentAt: r.sentAt ?? now, jurisdiction: jurisdiction)
                            r.dueAt = Deadlines.extended(due: base, jurisdiction: jurisdiction, days: useDefault ? nil : extraDays)
                            r.events.append(RequestEvent(at: now, kind: .extended, note: useDefault ? jurisdiction.extensionText : "\(extraDays) more days"))
                        }
                        extending = false
                        if let due = model.request(request.id)?.dueAt {
                            let id = request.id, company = model.vault.company(for: request.aiKey)
                            Task { await Reminders.moveDue(requestId: id, company: company, due: due) }
                        }
                    }
                    .buttonStyle(.secondary)
                }
                .card()
            }

            // Appeal
            if jurisdiction.appealAvailable,
               let appeal = RequestText.appeal(request: request, vault: model.vault, jurisdiction: jurisdiction,
                                               name: model.vault.settings.name ?? "", now: now) {
                VStack(alignment: .leading, spacing: 10) {
                    Button(showAppeal ? "Hide the appeal" : "Draft an appeal") { showAppeal.toggle() }
                        .buttonStyle(.secondary)
                    if showAppeal {
                        Text(appeal.subject).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                        Text(appeal.body).font(Typo.mono).foregroundStyle(Tok.text).textSelection(.enabled)
                        HStack(spacing: 10) {
                            Button("Copy") {
                                Clipboard.copy("\(appeal.subject)\n\n\(appeal.body)", sensitive: true)
                                copiedNote = "Appeal copied."
                            }
                            .buttonStyle(.secondary)
                            if case .email(let address) = request.channel, !address.isEmpty,
                               let url = URL(string: RequestText.mailto(to: address, subject: appeal.subject, body: appeal.body)) {
                                Button("Email it") { openURL(url) }.buttonStyle(.secondary)
                            }
                        }
                        Button("I sent the appeal") {
                            update(request) { $0.events.append(RequestEvent(at: now, kind: .appealed)) }
                            showAppeal = false
                        }
                        .buttonStyle(.textLink)
                    }
                }
            }

            // Complaint
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("File a complaint", icon: "megaphone")
                if let name = jurisdiction.rules.complaint.name {
                    if let link = jurisdiction.rules.complaint.url, let url = URL(string: link) {
                        Link(destination: url) {
                            HStack(spacing: 6) {
                                Text(name).font(Typo.bodyMedium).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                                Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Tok.muted)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    } else {
                        BodyText(name)
                    }
                }
                Button("Copy a summary") {
                    Clipboard.copy(RequestText.complaintSummary(request: request, vault: model.vault, jurisdiction: jurisdiction), sensitive: true)
                    copiedNote = "Summary copied."
                }
                .buttonStyle(.secondary)
                Button("I filed a complaint") {
                    update(request) { $0.events.append(RequestEvent(at: now, kind: .complained)) }
                }
                .buttonStyle(.textLink)
            }
            .card()

            if let copiedNote { MetaText(copiedNote) }

            // Receipt
            let receipt = RequestReceipt.make(request: request, vault: model.vault, now: now)
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel("Share my result", icon: "square.and.arrow.up")
                CardPreview(scale: 0.6, card: ReceiptCardView(receipt: receipt))
                ShareCardButton(title: "Share my result", subject: receipt.headline, card: ReceiptCardView(receipt: receipt))
            }
        }

        // Notes
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Notes", icon: "note.text")
            TextField("", text: $notes, prompt: Text("Add a note").foregroundStyle(Tok.muted), axis: .vertical)
                .font(Typo.body)
                .foregroundStyle(Tok.text)
                .lineLimit(2...8)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
                .onChange(of: notes) { _, value in update(request) { $0.notes = value } }
                .accessibilityLabel("Notes")
        }

        Button("Delete this request", role: .destructive) { confirmDelete = true }
            .buttonStyle(.secondary)
            .foregroundStyle(Tok.danger)
            .confirmationDialog("Delete this request?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.deleteRequest(request.id)
                    dismiss()
                }
            }
    }

    private func defaultExtraDays(_ jurisdiction: ResolvedJurisdiction) -> Int {
        if let months = jurisdiction.rules.deadline.extensionMonths { return months * 30 }
        return jurisdiction.rules.deadline.extensionDays ?? 30
    }

    private func reply(_ request: PrivacyRequest, _ kind: RequestEventKind) {
        update(request) { $0.events.append(RequestEvent(at: Date(), kind: kind)) }
        if RequestStatus.answeredKinds.contains(kind) { Reminders.cancel(ids: ["due-\(request.id)"]) }
    }

    private func update(_ request: PrivacyRequest, _ change: (inout PrivacyRequest) -> Void) {
        guard var current = model.request(request.id) else { return }
        change(&current)
        model.upsertRequest(current)
    }
}

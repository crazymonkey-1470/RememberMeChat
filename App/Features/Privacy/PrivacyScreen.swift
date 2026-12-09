import SwiftUI
import RMCCore

/// The Privacy tab (section 8.10) and the screens it leads to.
struct PrivacyScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.privacyPath) {
            PrivacyHome()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: PrivacyRoute.self) { route in
                    Group {
                        switch route {
                        case .service(let key): ServiceFactsView(key: key)
                        case .requests: RequestsListView()
                        case .request(let id): RequestDetailView(requestId: id)
                        case .rights: RightsView()
                        case .forgetList: ForgetListView()
                        case .report: TransparencyReportView()
                        }
                    }
                    .background(Tok.ground.ignoresSafeArea())
                    .toolbarBackground(Tok.ground, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .navigationBarTitleDisplayMode(.inline)
                }
        }
        .tint(Tok.text)
    }
}

/// Requests waiting, sent and overdue, for the tab summary.
enum RequestCounts {
    static func counts(_ requests: [PrivacyRequest], now: Date) -> (sent: Int, waiting: Int, overdue: Int)? {
        let sent = requests.filter { $0.sentAt != nil }
        guard !sent.isEmpty else { return nil }
        let overdue = sent.filter { RequestStatus.of($0, now: now).isOverdue }.count
        let waiting = sent.filter { $0.answeredAt == nil && !RequestStatus.of($0, now: now).isOverdue }.count
        return (sent.count, waiting, overdue)
    }

    static func summary(_ requests: [PrivacyRequest], now: Date) -> String? {
        guard let c = counts(requests, now: now) else { return nil }
        return "\(c.sent) \(c.sent == 1 ? "request" : "requests") sent · \(c.waiting) waiting · \(c.overdue) overdue"
    }

    /// The counts as tiles; an overdue count above zero is red.
    static func stats(_ requests: [PrivacyRequest], now: Date) -> [Stat]? {
        guard let c = counts(requests, now: now) else { return nil }
        return [Stat(value: "\(c.sent)", label: "sent"), Stat(value: "\(c.waiting)", label: "waiting"),
                Stat(value: "\(c.overdue)", label: "overdue", tint: c.overdue > 0 ? Tok.danger : Tok.heading)]
    }
}

struct PrivacyHome: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let now = Date()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Wordmark()
                    H1("Your data rights").accessibilityIdentifier("privacyTitle")
                    if RequestCounts.counts(model.vault.privacyRequests, now: now) == nil {
                        MetaText("Ask companies what they keep, and to delete it.")
                    }
                }
                if let stats = RequestCounts.stats(model.vault.privacyRequests, now: now),
                   let summary = RequestCounts.summary(model.vault.privacyRequests, now: now) {
                    StatRow(stats: stats, summary: summary)
                }

                CardSection("What each AI keeps", icon: "brain") {
                    ForEach(model.registry.known) { info in
                        NavigationLink(value: PrivacyRoute.service(info.key)) {
                            HStack(spacing: 10) {
                                Circle().fill(Tok.ai(info.key)).frame(width: 8, height: 8)
                                NavRow(title: "\(info.label) · \(info.company)", subtitle: info.gist)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("service-\(info.key)")
                    }
                }

                CardSection("Your requests", icon: "envelope") {
                    let requests = model.vault.privacyRequests.sorted { ($0.sentAt ?? $0.createdAt) > ($1.sentAt ?? $1.createdAt) }
                    if requests.isEmpty {
                        MetaText("No requests yet.").padding(.vertical, 6)
                    }
                    ForEach(requests.prefix(4)) { request in
                        NavigationLink(value: PrivacyRoute.request(request.id)) {
                            RequestRow(request: request, now: now)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("requestRow")
                    }
                    if requests.count > 4 {
                        NavigationLink(value: PrivacyRoute.requests) { NavRow(title: "All requests", trailing: "\(requests.count)") }
                            .buttonStyle(.plain)
                    }
                    Button("New request") {
                        model.sheet = .request(RequestSeed(aiKey: model.vault.importedAIs.first ?? "chatgpt"))
                    }
                    .buttonStyle(.primary)
                    .padding(.top, 8)
                    .accessibilityIdentifier("newRequest")
                }

                CardSection("Forget list", icon: "eye.slash") {
                    let entries = model.vault.forgetList()
                    NavigationLink(value: PrivacyRoute.forgetList) {
                        NavRow(title: entries.isEmpty ? "Nothing asked yet" : "\(entries.count) \(entries.count == 1 ? "thing" : "things") you asked an AI to forget",
                               subtitle: stillLine)
                    }
                    .buttonStyle(.plain)
                }

                CardSection("Know your rights", icon: "building.columns") {
                    NavigationLink(value: PrivacyRoute.rights) {
                        NavRow(title: currentPlace ?? "Choose where you live")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rightsRow")
                }

                CardSection("Share", icon: "square.and.arrow.up") {
                    NavigationLink(value: PrivacyRoute.report) {
                        NavRow(title: "My transparency report")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(Tok.ground.ignoresSafeArea())
    }

    private var stillLine: String? {
        let counts = model.vault.stillReportedCounts()
        let total = counts.map(\.count).reduce(0, +)
        return total > 0 ? "\(total) still reported" : nil
    }

    private var currentPlace: String? {
        guard let id = model.vault.settings.jurisdictionId, let j = model.jurisdictions.jurisdiction(id) else { return nil }
        if id == "us-state", let state = model.vault.settings.stateName { return state }
        return j.label
    }
}

struct RequestRow: View {
    @Environment(AppModel.self) private var model
    var request: PrivacyRequest
    var now: Date
    /// The first row of a card has no line above it.
    var first = false

    var body: some View {
        let status = RequestStatus.of(request, now: now)
        VStack(spacing: 0) {
            if !first { RowDivider() }
            HStack(alignment: .top, spacing: 10) {
                Circle().fill(Tok.ai(request.aiKey)).frame(width: 8, height: 8).padding(.top, 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.vault.company(for: request.aiKey)).font(Typo.bodyMedium).foregroundStyle(Tok.text)
                    MetaText(RequestText.kindsLabel(request.kinds))
                    MetaText(request.sentAt.map { "Sent \(DateText.short($0))" } ?? "Not sent yet")
                }
                Spacer(minLength: 8)
                Text(status.text())
                    .font(Typo.metaMedium)
                    .foregroundStyle(status.isOverdue ? Tok.danger : Tok.text)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .medium)).foregroundStyle(Tok.muted).padding(.top, 2)
            }
            .padding(.top, 10)
            .padding(.bottom, deadline(status) == nil ? 10 : 8)
            // How much of the company's time to answer has gone; full and red once it's overdue.
            if let fraction = deadline(status) {
                ProgressBar(fraction: fraction, tint: status.isOverdue ? Tok.danger : Tok.heading)
                    .padding(.leading, 18)
                    .padding(.bottom, 12)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func deadline(_ status: RequestStatus) -> Double? {
        switch status {
        case .overdue: return 1
        case .due(let due):
            guard let sent = request.sentAt, due > sent else { return nil }
            return now.timeIntervalSince(sent) / due.timeIntervalSince(sent)
        default: return nil
        }
    }
}

struct RequestsListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let now = Date()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                H1("Your requests").padding(.bottom, 12)
                let requests = model.vault.privacyRequests.sorted { ($0.sentAt ?? $0.createdAt) > ($1.sentAt ?? $1.createdAt) }
                if requests.isEmpty { MetaText("No requests yet.") }
                if !requests.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(requests.enumerated()), id: \.element.id) { index, request in
                            NavigationLink(value: PrivacyRoute.request(request.id)) { RequestRow(request: request, now: now, first: index == 0) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("requestRow")
                        }
                    }
                    .card(padding: 14)
                }
                Button("New request") {
                    model.sheet = .request(RequestSeed(aiKey: model.vault.importedAIs.first ?? "chatgpt"))
                }
                .buttonStyle(.primary)
                .padding(.top, 16)
            }
            .padding(20)
        }
    }
}

// MARK: - 8.12 AI privacy facts

struct ServiceFactsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    var key: String

    var body: some View {
        let info = model.registry.info(for: key)
        let verified = VerifiedDate.text(model.registry.lastVerified)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Circle().fill(Tok.ai(key)).frame(width: 10, height: 10)
                    H1("\(info.label) by \(info.company)")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("serviceTitle")

                block("Its memory", icon: "memorychip", info.memory)
                block("Its copy of your chats", icon: "bubble.left.and.bubble.right", info.theirCopy)
                block("Trained models", icon: "cpu", info.models)

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("Controls", icon: "slider.horizontal.3")
                    control("Memory", info.controls.memory)
                    control("Chats", info.controls.chats)
                    control("Training", info.controls.training)
                    if let privateMode = info.controls.privateMode { control("Private mode", privateMode) }
                    control("Export", info.controls.export)
                    if let url = URL(string: info.website) {
                        Link("Open \(info.label)", destination: url).buttonStyle(.secondary)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("How to ask \(info.company)", icon: "envelope")
                    switch RequestText.channel(for: key) {
                    case .email(let address): control("Email", address)
                    case .form(let portal): control("Form", portal)
                    case .manual: EmptyView()
                    }
                    BodyText(info.request.steps)
                    MetaText(info.request.caveat)
                    Button("Start a request") {
                        model.sheet = .request(RequestSeed(aiKey: key))
                    }
                    .buttonStyle(.primary)
                }
                .card()

                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("Sources", icon: "link")
                    ForEach(info.sources, id: \.self) { source in
                        Button {
                            if let url = URL(string: source.url) { openURL(url) }
                        } label: {
                            HStack {
                                Text(source.title).font(Typo.row).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Tok.muted)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()

                MetaText("Summaries of \(info.company)'s published pages, checked \(verified). Menus and policies change, so check the sources.")
                ShareCardButton(title: "Share this card", subject: "\(info.label) by \(info.company)",
                                card: ServiceCardView(info: info, date: Date()))
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }

    private func block(_ title: String, icon: String, _ text: String) -> some View {
        CardSection(title, icon: icon) {
            BodyText(text).padding(.top, 4)
        }
    }

    private func control(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MetaText(title)
            Text(value).font(Typo.row).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
}

enum VerifiedDate {
    /// "2026-12-05" → "December 5, 2026".
    static func text(_ ymd: String) -> String {
        let parts = ymd.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return ymd }
        var comps = DateComponents()
        comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]; comps.hour = 12
        guard let date = Calendar(identifier: .gregorian).date(from: comps) else { return ymd }
        return DateText.long(date)
    }
}

// MARK: - Forget list

struct ForgetListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let entries = model.vault.forgetList()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                H1("Forget list").padding(.bottom, 6)
                MetaText("Asking an AI to forget doesn't change the fact's grade or remove it from the app.").padding(.bottom, 12)
                if entries.isEmpty {
                    MetaText("Nothing yet. Open a fact and tap \u{201C}Ask … to forget this\u{201D}.")
                }
                if !entries.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            Button {
                                let latest = entry.asks.max { $0.at < $1.at }?.aiKey
                                model.sheet = .forget(aiKey: latest, factIds: entry.factId.map { [$0] } ?? [])
                            } label: {
                                VStack(alignment: .leading, spacing: 0) {
                                    if index > 0 { RowDivider() }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.text).font(Typo.row).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                        ForEach(Array(entry.asks.enumerated()), id: \.offset) { _, ask in
                                            let label = model.vault.label(for: ask.aiKey)
                                            HStack(spacing: 6) {
                                                Circle().fill(Tok.ai(ask.aiKey)).frame(width: 6, height: 6)
                                                MetaText(ForgetText.status(ask.status, ai: label), color: ask.status.isReported ? Tok.guessText : Tok.muted)
                                            }
                                        }
                                    }
                                    .padding(.vertical, 10)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .card(padding: 14)
                }
            }
            .padding(20)
        }
    }
}

// MARK: - 8.15 Know your rights

struct RightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let settings = model.vault.settings
        let resolved = model.jurisdictions.resolve(id: settings.jurisdictionId, state: settings.stateName, country: settings.countryName)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                H1("Know your rights")
                JurisdictionPicker(
                    id: settings.jurisdictionId,
                    state: settings.stateName,
                    country: settings.countryName
                ) { id, state, country in
                    model.mutate {
                        $0.settings.jurisdictionId = id
                        $0.settings.stateName = state
                        $0.settings.countryName = country
                    }
                }
                if settings.jurisdictionId != nil {
                    RightsBullets(resolved: resolved)
                } else {
                    MetaText("Choose where you live to see what you can ask for.")
                }
                VStack(alignment: .leading, spacing: 8) {
                    bullet("Deleting your data doesn't remove it from AI models that were already trained on it.")
                    bullet("This isn't legal advice.")
                }
                .card()
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").font(Typo.body).foregroundStyle(Tok.muted)
            BodyText(text)
        }
    }
}

struct RightsBullets: View {
    var resolved: ResolvedJurisdiction

    var body: some View {
        let rules = resolved.rules
        VStack(alignment: .leading, spacing: 16) {
            if let note = resolved.note { MetaText(note, color: Tok.guessText) }
            if let law = resolved.lawName { MetaText(law) }
            group("What you can ask", icon: "checklist") { ForEach(rules.rights, id: \.self) { bullet($0) } }
            group("Deadlines", icon: "clock") { bullet(String(rules.deadline.text.prefix(1)).uppercased() + String(rules.deadline.text.dropFirst())) }
            group("Appeals", icon: "arrow.uturn.backward") {
                if rules.appeal.available {
                    bullet("If the company says no, you can appeal. It has \(resolved.appealDays) days to answer\(rules.appeal.typical == true ? " in most states" : "").")
                } else {
                    bullet("There's no formal appeal step. You can complain to the regulator instead.")
                }
            }
            group("Where to complain", icon: "megaphone") {
                if let name = rules.complaint.name {
                    if let link = rules.complaint.url, let url = URL(string: link) {
                        Link(destination: url) {
                            HStack(spacing: 6) {
                                Text(name).font(Typo.bodyMedium).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                                Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Tok.muted)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    } else {
                        bullet(name)
                    }
                } else {
                    bullet("Check your country's data protection authority.")
                }
            }
            if !rules.notes.isEmpty { MetaText(rules.notes) }
        }
        .accessibilityIdentifier("rightsBullets")
    }

    private func group<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        CardSection(title, icon: icon) {
            VStack(alignment: .leading, spacing: 6) { content() }.padding(.top, 4)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").font(Typo.body).foregroundStyle(Tok.muted)
            BodyText(text)
        }
    }
}

/// Where you live: the jurisdiction, plus the state (US) or the optional country (EU).
struct JurisdictionPicker: View {
    @Environment(AppModel.self) private var model
    var id: String?
    var state: String?
    var country: String?
    var onChange: (String?, String?, String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Menu {
                ForEach(model.jurisdictions.jurisdictions) { j in
                    Button(j.label) { onChange(j.id, j.id == "us-state" ? state : nil, j.id == "eu" ? country : nil) }
                }
            } label: {
                pickerLabel("Where you live", value: id.flatMap { model.jurisdictions.jurisdiction($0)?.label } ?? "Choose where you live")
            }
            .accessibilityIdentifier("jurisdictionPicker")
            if id == "us-state" {
                Menu {
                    ForEach(model.jurisdictions.usStates, id: \.self) { name in
                        Button(name) { onChange(id, name, nil) }
                    }
                } label: {
                    pickerLabel("State", value: state ?? "Pick your state")
                }
            }
            if id == "eu" {
                TextField("", text: Binding(get: { country ?? "" }, set: { onChange(id, nil, $0.isEmpty ? nil : $0) }),
                          prompt: Text("Country (optional)").foregroundStyle(Tok.muted))
                    .font(Typo.body)
                    .foregroundStyle(Tok.text)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tok.ground))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
                    .accessibilityLabel("Country (optional)")
            }
        }
    }

    private func pickerLabel(_ title: String, value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                MetaText(title)
                Text(value).font(Typo.bodyMedium).foregroundStyle(Tok.text)
            }
            Spacer()
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(Tok.muted)
        }
        .padding(12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
    }
}

// MARK: - 8.16 Transparency report

struct TransparencyReportView: View {
    @Environment(AppModel.self) private var model
    @State private var excluded: Set<String> = []

    var body: some View {
        let data = TransparencyReportData.make(from: model.vault, now: Date())
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                H1("My transparency report")
                CardPreview(scale: 0.8, card: TransparencyCardView(data: data, excluded: excluded))
                    .accessibilityIdentifier("reportCard")
                if !data.companyLines.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionLabel("Include", icon: "checklist")
                        ForEach(data.companyLines) { line in
                            Toggle(line.line, isOn: Binding(
                                get: { !excluded.contains(line.id) },
                                set: { on in if on { excluded.remove(line.id) } else { excluded.insert(line.id) } }))
                        }
                    }
                    .card()
                }
                MetaText("The card never shows what an AI said about you.")
                ShareCardButton(title: "Share", subject: "My AI transparency report",
                                card: TransparencyCardView(data: data, excluded: excluded))
            }
            .padding(20)
            .padding(.bottom, 24)
        }
    }
}

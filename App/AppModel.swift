import SwiftUI
import RMCCore

/// The tabs. "Profile" (first called "You") is the page of pages (Andrew, Dec 10): profile, timeline, privacy, settings and the rest.
/// Grade was a tab until Dec 12, when it moved to a card under the profile (Andrew).
enum AppTab: Hashable { case map, add, you }

/// What a privacy request sheet starts with. A new request only asks to see the data: deleting it is the person's own
/// choice, unless they started from a delete action (which passes `.delete`). With `draftId`, the sheet reopens that
/// saved draft as it was, edits and all.
struct RequestSeed: Equatable, Hashable {
    var aiKey: String
    var factKeys: [String] = []
    var kinds: Set<RequestKind> = [.access]
    var startAtPreview = false
    var draftId: String?
}

extension RequestSeed {
    /// "Finish and send": the same draft, at its preview.
    init(draft: PrivacyRequest) {
        self.init(aiKey: draft.aiKey, factKeys: draft.factKeys, kinds: draft.kinds, startAtPreview: true, draftId: draft.id)
    }
}

enum ActiveSheet: Identifiable, Equatable {
    case data
    case resultsCard
    case reveal(aiKey: String)
    case settingsCheck(aiKey: String)
    case detail(factId: String)
    case forget(aiKey: String?, factIds: [String])
    case request(RequestSeed)

    var id: String {
        switch self {
        case .data: return "data"
        case .resultsCard: return "results"
        case .reveal(let ai): return "reveal-\(ai)"
        case .settingsCheck(let ai): return "settings-\(ai)"
        case .detail(let id): return "detail-\(id)"
        case .forget(let ai, let ids): return "forget-\(ai ?? "")-\(ids.joined(separator: ","))"
        case .request(let seed): return "request-\(seed.aiKey)-\(seed.factKeys.joined(separator: ","))"
        }
    }
}

/// The pages of the Profile tab. The privacy pages open from the Privacy page, so a path to one of them starts with
/// `.privacy`.
enum YouRoute: Hashable {
    case profile
    case grade
    case timeline
    case sensitive
    case compare
    case facts
    case changes
    case privacy
    case service(String)
    case requests
    case request(String)
    case rights
    case forgetList
    case report
}

enum ToastAction: Equatable { case undoDelete(RemovedFact), gradeThem }

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var detail: String?
    var action: ToastAction?

    var actionTitle: String? {
        switch action {
        case .undoDelete: return "Undo"
        case .gradeThem: return "Grade them"
        case nil: return nil
        }
    }
}

struct GradeUndo: Equatable {
    var factId: String
    var key: String
    var previous: Grade?
    var fromDeck: Bool
}

/// App state. Every rule lives in RMCCore; this holds the vault, saves it, and tracks navigation.
@MainActor
@Observable
final class AppModel {
    var vault: Vault
    private(set) var isSample: Bool
    var tab: AppTab = .map
    var sheet: ActiveSheet?
    var youPath: [YouRoute] = []
    var mapFilter: String?
    var selectedGroupId: String?
    var toast: Toast?
    var saveFailed = false
    var loadProblem: String?
    /// Set when "Clear sample" couldn't leave the sample; shown in the sample bar.
    var sampleProblem: String?
    /// Set when "Delete everything" found files still there afterwards; names them.
    var deleteProblem: String?
    var isLocked = false
    var isCovered = false
    private(set) var gradeUndoStack: [GradeUndo] = []
    private(set) var gradingSession = UUID()
    /// Only swiped cards count toward the deck. Undoing a detail-sheet edit leaves the counter alone.
    var gradedThisSession: Int { gradeUndoStack.lazy.filter { $0.fromDeck }.count }
    /// Shown in Your data when the last restore failed.
    var restoreError: String?
    /// A reply shared from another app, waiting for the Add screen to open Review (phase 2, S1).
    var sharedReply: String?
    /// Set by "Play it on the map" (Timeline): the map's time slider plays once, then clears it.
    var playMapTimeline = false
    /// A part of Your data to scroll to when it opens ("tidy" from the tidy-up nudge).
    var dataScrollTarget: String?

    let launch: LaunchOptions
    @ObservationIgnored private let realStore: any VaultStore
    @ObservationIgnored private let sampleStore: any VaultStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var wentToBackground = false
    /// Facts unticked on Review in the earlier parts of a reply that isn't complete yet, by AI. Never saved.
    @ObservationIgnored private var untickedInEarlierParts: [String: Set<String>] = [:]
    let shareStore: PendingShareStore?

    init(launch: LaunchOptions = .current, realStore: (any VaultStore)? = nil, sampleStore: (any VaultStore)? = nil) {
        self.launch = launch
        var real: any VaultStore = realStore ?? (launch.resetState ? InMemoryVaultStore() : FileVaultStore(fileName: "vault.json"))
        #if DEBUG
        if launch.unreadableMap { real = UnreadableVaultStore() }
        #endif
        let sample: any VaultStore = sampleStore ?? (launch.resetState ? InMemoryVaultStore() : FileVaultStore(fileName: "sample.json"))
        self.realStore = real
        self.sampleStore = sample
        let now = Date()

        var loaded = Vault(now: now)
        var sampleMode = false
        var problem: String?
        if launch.sample {
            loaded = SamplePerson.vault(now: now)
            sampleMode = true
        } else if sample.exists, let v = try? sample.load() {
            loaded = v
            sampleMode = true
        } else {
            do {
                loaded = try real.load() ?? Vault(now: now)
            } catch {
                problem = "Your saved map couldn't be read, so What AI Knows started fresh. The old file was kept."
                (real as? FileVaultStore).map { _ = $0.quarantine() }
            }
        }
        // Facts an older version only hid when they were deleted leave the file now.
        let purged = loaded.purgeDeleted() > 0
        if launch.gradeSample { SamplePerson.applyGradingScenario(to: &loaded, now: now) }
        if let j = launch.jurisdiction { loaded.settings.jurisdictionId = j }
        if launch.motion == false { loaded.settings.motion = false }
        vault = loaded
        isSample = sampleMode
        loadProblem = problem
        isLocked = loaded.settings.appLock && !launch.resetState
        shareStore = Self.makeShareStore(launch)
        #if DEBUG
        if let screen = launch.screen { DemoData.apply(screen: screen, to: self) }
        #endif
        if (sampleMode && launch.sample) || purged { saveNow() }
    }

    /// The App Group store the share extension writes to. Debug builds fall back to a local folder when the
    /// group isn't available (simulator test runs build without signing), and `-RMCShareFixture` puts a
    /// fixture there as if it had been shared.
    private static func makeShareStore(_ launch: LaunchOptions) -> PendingShareStore? {
        #if DEBUG
        let store = PendingShareStore.appGroup() ?? PendingShareStore(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("PendingShareDebug"))
        if launch.resetState { store.clear() }
        if let name = launch.shareFixture, let text = PasteFixtures.all[name] { try? store.save(text) }
        return store
        #else
        return PendingShareStore.appGroup()
        #endif
    }

    /// Takes a reply shared from another app, if there is one, and opens the Add screen, which shows Review.
    func takeSharedReply() {
        guard let text = shareStore?.take() else { return }
        sharedReply = text
        sheet = nil
        tab = .add
    }

    var store: any VaultStore { isSample ? sampleStore : realStore }

    /// The Profile tab shows once there's a map: before that, the app is just: add an AI, see the result, check it.
    var showsYouTab: Bool { hasFacts }

    /// Opens a page of the Profile tab.
    func open(_ route: YouRoute) {
        sheet = nil
        tab = .you
        youPath = [route]
    }

    /// Opens Your data at Tidy up duplicates.
    func openTidy() {
        dataScrollTarget = "tidy"
        sheet = .data
    }

    /// Opens the Privacy page of the Profile tab, and `routes` from there.
    func openPrivacy(_ routes: [YouRoute] = []) {
        tab = .you
        youPath = [.privacy] + routes
    }
    /// vault.json, for the Troubleshooting encryption line; nil with an in-memory store.
    var realVaultURL: URL? { (realStore as? FileVaultStore)?.url }
    var registry: ServiceRegistry { .shared }
    var jurisdictions: JurisdictionRegistry { .shared }
    var hasFacts: Bool { !vault.visibleFacts.isEmpty || !vault.imports.isEmpty }

    // MARK: Saving

    /// Applies a change and saves 300 ms after the last one.
    func mutate(_ change: (inout Vault) -> Void) {
        change(&vault)
        vault.updatedAt = Date()
        scheduleSave()
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try store.save(vault, includeInBackups: vault.settings.includeInBackups)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isCovered = false
            takeSharedReply()
            if wentToBackground && vault.settings.appLock { isLocked = true }
            wentToBackground = false
        case .inactive:
            isCovered = true
            saveNow()
        case .background:
            isCovered = true
            wentToBackground = true
            saveNow()
        @unknown default:
            break
        }
    }

    var motionEnabled: Bool { vault.settings.motion && launch.motion != false }

    /// Light or dark as chosen in Settings; nil follows the iPhone (light mode, Dec 11).
    var colorScheme: ColorScheme? {
        switch launch.appearance ?? vault.settings.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    // MARK: Sample

    func loadSample() {
        saveNow()
        // The sample has its own settings; it keeps the light or dark choice, so the app doesn't change color.
        let appearance = vault.settings.appearance
        vault = SamplePerson.vault(now: Date())
        vault.settings.appearance = appearance
        isSample = true
        sampleProblem = nil
        resetMapSession()
        saveNow()
    }

    /// Leaves the sample for your own map. Your saved map is read first: if it can't be read, nothing is deleted and
    /// the sample stays, so an unreadable map is never swapped for an empty one. Returns false when it stayed.
    @discardableResult
    func clearSample() -> Bool {
        guard isSample else { return true }
        let saved: Vault?
        do {
            saved = try realStore.load()
        } catch {
            sampleProblem = Self.unreadableMapMessage
            return false
        }
        do {
            try sampleStore.delete()
        } catch {
            sampleProblem = "The sample couldn't be cleared, so it stays for now. Your saved map wasn't changed. Try again."
            return false
        }
        // A save waiting to run belongs to the sample.
        saveTask?.cancel()
        saveTask = nil
        sampleProblem = nil
        isSample = false
        // A light or dark choice made while the sample was open stays.
        let appearance = vault.settings.appearance
        vault = saved ?? Vault(now: Date())
        if vault.settings.appearance != appearance {
            vault.settings.appearance = appearance
            saveNow()
        }
        resetMapSession()
        return true
    }

    static let unreadableMapMessage = "Your saved map couldn't be opened, so the sample stays for now. Nothing was deleted."

    private func resetGrading() {
        gradingSession = UUID()
        gradeUndoStack = []
    }

    /// Only called after replacing the vault. Never let an old Undo put a fact into a different map.
    private func resetMapSession() {
        resetGrading()
        toastTask?.cancel()
        toastTask = nil
        toast = nil
        untickedInEarlierParts = [:]
        mapFilter = nil
        selectedGroupId = nil
        sheet = nil
        youPath = []
        tab = .map
    }

    // MARK: Imports

    func applyImport(_ prepared: PreparedImport) -> ImportResult {
        var prepared = prepared
        // A reply in parts: what was unticked in earlier parts is still in the reply when the forget check runs on the
        // last part. Kept in memory only, and dropped once the reply is complete.
        if prepared.origin == .asked {
            let key = prepared.aiKey
            if vault.importPlan(for: key) == .continuePart { prepared.untickedKeys.formUnion(untickedInEarlierParts[key] ?? []) }
            untickedInEarlierParts[key] = prepared.reply.complete ? nil : prepared.untickedKeys
        }
        var result: ImportResult?
        mutate { result = $0.apply(prepared, now: Date()) }
        saveNow()
        if prepared.origin == .asked && prepared.reply.complete { scheduleCheckup() }
        return result!
    }

    // MARK: Monthly check-up

    static let checkupId = "checkup"

    /// Turns the monthly check-up reminder on or off. Returns false when reminders are off for the app.
    func setCheckup(_ on: Bool) async -> Bool {
        guard on else {
            mutate { $0.settings.checkupReminder = false }
            Reminders.cancel(ids: [Self.checkupId])
            return true
        }
        let ok = await scheduleCheckupNow()
        mutate { $0.settings.checkupReminder = ok }
        return ok
    }

    /// Moves the reminder to a month after the latest reply, when it's on.
    func scheduleCheckup() {
        guard vault.settings.checkupReminder == true, !isSample else { return }
        Task { _ = await scheduleCheckupNow() }
    }

    /// The reminder says only that it's time to ask again: never a fact, since it can show on the lock screen.
    private func scheduleCheckupNow() async -> Bool {
        Reminders.cancel(ids: [Self.checkupId])
        let due = Checkup.due(for: vault) ?? Date().addingTimeInterval(Double(Checkup.everyDays) * 86_400)
        // 9:00 on the day it's due; if that has passed (no reply for a month, or due later today), tomorrow at 9:00.
        var at = Reminders.nineAM(on: due)
        if at <= Date() { at = Reminders.nineAM(on: Date().addingTimeInterval(86_400)) }
        return await Reminders.schedule(id: Self.checkupId, title: "Time for your monthly check-up",
                                        body: "Ask your AIs again to see what they've learned about you since last time.",
                                        at: at)
    }

    // MARK: Grades and edits

    func fact(_ id: String) -> Fact? { vault.facts[id] }

    func grade(_ factId: String, _ value: GradeValue?, deckSession: UUID? = nil) {
        // A swipe finishes after its animation, possibly after a restore with the same fact IDs.
        if let deckSession, deckSession != gradingSession { return }
        guard let fact = vault.facts[factId] else { return }
        gradeUndoStack.append(GradeUndo(factId: factId, key: fact.key, previous: vault.grades[fact.key],
                                        fromDeck: deckSession != nil))
        mutate { $0.grade(factId: factId, value, now: Date()) }
    }

    /// Reverses the last grade and returns its fact id.
    @discardableResult
    func undoLastGrade() -> String? {
        guard let last = gradeUndoStack.popLast() else { return nil }
        mutate { $0.setGrade(key: last.key, last.previous, now: Date()) }
        return last.factId
    }

    func edit(_ factId: String, text: String) { mutate { $0.edit(factId: factId, text: text, now: Date()) } }
    func move(_ factId: String, to category: FactCategory) { mutate { $0.move(factId: factId, to: category, now: Date()) } }

    /// The removed fact lives only in the toast, in memory, until Undo or the toast goes.
    func deleteFact(_ factId: String) {
        var removed: RemovedFact?
        mutate { removed = $0.delete(factId: factId, now: Date()) }
        if let removed { showToast(Toast(message: "Deleted from this app", action: .undoDelete(removed)), seconds: 6) }
    }

    func undoDelete(_ removed: RemovedFact) {
        mutate { $0.undoDelete(removed, now: Date()) }
        toast = nil
    }

    // MARK: Toasts

    func showToast(_ toast: Toast, seconds: Double = 4) {
        self.toast = toast
        toastTask?.cancel()
        let id = toast.id
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self?.toast?.id == id else { return }
            self?.toast = nil
        }
    }

    func performToastAction(_ displayed: Toast) {
        guard toast?.id == displayed.id, let action = displayed.action else { return }
        switch action {
        case .undoDelete(let removed): undoDelete(removed)
        case .gradeThem:
            toast = nil
            open(.grade)
        }
    }

    // MARK: Merge (M8)

    func applyMerge(reply: String, list: MergeList) throws -> MergeResult {
        var copy = vault
        let result = try copy.applyMerge(reply: reply, list: list, now: Date())
        vault = copy
        resetGrading()
        scheduleSave()
        return result
    }

    func undoMerge() { mutate { $0.undoMerge(now: Date()) } }

    // MARK: Backups

    func backupData() throws -> Data { try Backup.encode(vault, exportedAt: Date()) }

    func markBackedUp() { mutate { $0.settings.lastBackupAt = Date() } }

    /// Replaces everything with a restored vault (and leaves sample mode).
    func restore(_ restored: Vault) {
        if isSample {
            try? sampleStore.delete()
            isSample = false
            sampleProblem = nil
        }
        vault = restored
        resetMapSession()
        saveNow()
    }

    /// Deletes every file the app writes, in its own container and the App Group's: the map, the sample, any
    /// unreadable copies kept aside and a pending share. Then it looks again. Returns false, with `deleteProblem` set,
    /// when anything is still there.
    @discardableResult
    func deleteEverything() -> Bool {
        // A save waiting to run would write the old map back.
        saveTask?.cancel()
        saveTask = nil
        var left = realStore.wipe() + sampleStore.wipe()
        if let shareStore {
            shareStore.clear()
            if shareStore.hasPending { left.append(shareStore.fileURL.lastPathComponent) }
        }
        sharedReply = nil
        isSample = false
        sampleProblem = nil
        vault = Vault(now: Date())
        loadProblem = nil
        Reminders.cancelAll()
        resetMapSession()
        deleteProblem = left.isEmpty ? nil
            : "These files are still on this iPhone: \(left.joined(separator: ", ")). Try again. If they stay, deleting the app removes them."
        return left.isEmpty
    }

    // MARK: Forget

    func askToForget(aiKey: String, factIds: [String]) {
        mutate { $0.askToForget(aiKey: aiKey, factIds: factIds, now: Date()) }
    }

    func setChecklist(aiKey: String, step: String, ticked: Bool) {
        mutate { $0.setForgetChecklist(aiKey: aiKey, step: step, ticked: ticked, now: Date()) }
    }

    // MARK: Requests

    func upsertRequest(_ request: PrivacyRequest) {
        mutate { vault in
            if let i = vault.privacyRequests.firstIndex(where: { $0.id == request.id }) { vault.privacyRequests[i] = request }
            else { vault.privacyRequests.append(request) }
        }
    }

    func request(_ id: String) -> PrivacyRequest? { vault.privacyRequests.first { $0.id == id } }

    func deleteRequest(_ id: String) {
        mutate { $0.privacyRequests.removeAll { $0.id == id } }
        Reminders.cancel(ids: ["due-\(id)"])
    }

    func resolvedJurisdiction(for request: PrivacyRequest) -> ResolvedJurisdiction {
        jurisdictions.resolve(id: request.jurisdictionId, state: request.stateName, country: request.countryName)
    }

    // MARK: Nudges

    var nudges: [Nudge] { Nudges.current(vault: vault, now: Date(), isSample: isSample) }

    func dismissNudge(_ id: String) { mutate { $0.settings.dismissed[id] = Date() } }
}

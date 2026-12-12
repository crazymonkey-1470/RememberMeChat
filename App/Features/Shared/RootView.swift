import SwiftUI
import RMCCore
@preconcurrency import LocalAuthentication

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if model.isSample { SampleBar() }
            if model.saveFailed { SaveFailedBar() }
            TabView(selection: $model.tab) {
                MapScreen()
                    .tabItem { Label("Map", systemImage: "circle.hexagongrid") }
                    .tag(AppTab.map)
                GradeScreen()
                    .tabItem { Label("Grade", systemImage: "rectangle.stack") }
                    .tag(AppTab.grade)
                AddAIScreen()
                    .tabItem { Label("Add an AI", systemImage: "plus.circle") }
                    .tag(AppTab.add)
                // The page of pages (profile, timeline, privacy, settings…) waits until there's a map (Stage 1).
                if model.showsYouTab {
                    YouScreen()
                        .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                        .tag(AppTab.you)
                }
            }
            .tint(Tok.heading)
        }
        .toggleStyle(.rmc)
        .background(Tok.ground.ignoresSafeArea())
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 64) }
        .sheet(item: $model.sheet) { sheet in
            SheetContent(sheet: sheet)
                .environment(model)
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(phase)
            Shield.shared.update(model: model) // right away, before iOS takes the app switcher snapshot
        }
        .onChange(of: model.isLocked || model.isCovered, initial: true) { _, _ in Shield.shared.update(model: model) }
        .onChange(of: model.colorScheme, initial: true) { _, scheme in
            // Light or dark is set on the windows, so sheets follow too. SwiftUI's preferredColorScheme isn't used:
            // a sheet kept the old mode after going back to Match iPhone (nil) with it (smoke test, Dec 11).
            for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                for window in scene.windows { window.overrideUserInterfaceStyle = Shield.style(scheme) }
            }
            Shield.shared.update(model: model)
        }
        .task { model.takeSharedReply() } // a reply shared while the app wasn't running
    }

    /// Set before the tab bar is first made (called from the app's init).
    static func configureTabBar() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Tok.ground)
        appearance.shadowColor = UIColor(Tok.divider)
        let normal = appearance.stackedLayoutAppearance.normal
        normal.iconColor = UIColor(Tok.muted)
        normal.titleTextAttributes = [.foregroundColor: UIColor(Tok.muted)]
        let selected = appearance.stackedLayoutAppearance.selected
        selected.iconColor = UIColor(Tok.heading)
        selected.titleTextAttributes = [.foregroundColor: UIColor(Tok.heading)]
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}

/// "Sample person · Clear sample" on every screen while the sample is loaded.
struct SampleBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row
            if let problem = model.sampleProblem {
                MetaText(problem, color: Tok.danger)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("sampleProblem")
            }
        }
        .padding(.horizontal, 20)
        .background(Tok.guessBg.opacity(0.6))
        .onChange(of: model.sampleProblem) { _, problem in
            if let problem { AccessibilityNotification.Announcement(problem).post() }
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            Text("Sample person").font(Typo.meta).foregroundStyle(Tok.guessText)
            Text("·").font(Typo.meta).foregroundStyle(Tok.muted)
            Button { model.clearSample() } label: {
                Text("Clear sample")
                    .font(Typo.metaMedium)
                    .foregroundStyle(Tok.heading)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("clearSample")
            Spacer()
        }
    }
}

struct SaveFailedBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 8) {
            Text("Couldn't save your map on this iPhone.").font(Typo.meta).foregroundStyle(Tok.danger)
            Spacer()
            Button("Export backup") { model.sheet = .data }
                .font(Typo.metaMedium).foregroundStyle(Tok.heading).frame(minHeight: 32)
        }
        .padding(.horizontal, 20)
        .background(Tok.surface)
    }
}

struct ToastView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let toast = model.toast {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(toast.message).font(Typo.bodyMedium).foregroundStyle(Tok.onHeading)
                    if let detail = toast.detail {
                        Text(detail).font(Typo.meta).foregroundStyle(Tok.onHeading.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if let action = toast.action, let title = toast.actionTitle {
                    Button { model.performToastAction(action) } label: {
                        Text(title)
                            .font(Typo.bodyMedium)
                            .foregroundStyle(Tok.onHeading)
                            .underline()
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("toastAction")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16).fill(Tok.heading))
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("toast")
        }
    }
}

/// The app switcher cover and the app lock (4.3), shown in their own window above everything else.
/// In the main view they'd sit under any open sheet, so a sheet full of facts would show in the
/// app switcher and stay usable while the app is locked.
@MainActor
final class Shield {
    static let shared = Shield()
    private(set) var window: UIWindow?

    static func style(_ scheme: ColorScheme?) -> UIUserInterfaceStyle {
        switch scheme {
        case .light: return .light
        case .dark: return .dark
        default: return .unspecified
        }
    }

    func update(model: AppModel) {
        guard model.isLocked || model.isCovered else {
            guard let window else { return }
            window.isHidden = true
            self.window = nil
            window.windowScene?.windows.first { $0.windowLevel == .normal }?.makeKey()
            return
        }
        if window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            let host = UIHostingController(rootView: ShieldView().environment(model))
            host.view.backgroundColor = UIColor(Tok.ground)
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.rootViewController = host
            self.window = window
        }
        // Its own window, so it takes the light or dark choice here rather than from the main view.
        window?.overrideUserInterfaceStyle = Self.style(model.colorScheme)
        window?.isHidden = false
        if model.isLocked { window?.makeKey() }
    }
}

struct ShieldView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.isLocked { LockView() } else { PrivacyCover() }
    }
}

/// Covers the app until Face ID (or the passcode) unlocks it.
struct LockView: View {
    @Environment(AppModel.self) private var model
    @State private var failed = false
    @State private var unavailable = false

    var body: some View {
        ZStack {
            Tok.ground.ignoresSafeArea()
            VStack(spacing: 16) {
                Wordmark()
                H2("What AI Knows is locked")
                if unavailable {
                    MetaText("Face ID and the passcode can't be used right now. Try again in a moment.", color: Tok.danger)
                } else if failed {
                    MetaText("That didn't work. Try again.", color: Tok.danger)
                }
                Button("Unlock") { Task { await unlock() } }
                    .buttonStyle(.primary)
                    .frame(maxWidth: 240)
            }
            .padding(32)
        }
        .task { await unlock() }
    }

    private func unlock() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Only a phone with no passcode at all opens without one: there's nothing to lock with. Any other reason
            // (Face ID locked out, the system busy) keeps the app locked (Codex audit, Dec 11).
            if error?.domain == LAErrorDomain && error?.code == LAError.Code.passcodeNotSet.rawValue {
                model.isLocked = false
            } else {
                unavailable = true
            }
            return
        }
        unavailable = false
        do {
            if try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock What AI Knows") {
                model.isLocked = false
                failed = false
            }
        } catch {
            failed = true
        }
    }
}

/// Routes the active sheet to its view.
struct SheetContent: View {
    var sheet: ActiveSheet
    var body: some View {
        switch sheet {
        case .data: YourDataSheet().rmcSheet()
        case .resultsCard: ResultsCardSheet().rmcSheet()
        case .reveal(let ai): RevealSheet(aiKey: ai).rmcSheet()
        case .settingsCheck(let ai): SettingsCheckSheet(aiKey: ai).rmcSheet()
        case .detail(let id): FactDetailSheet(factId: id).rmcSheet(startLarge: false)
        case .forget(let ai, let ids): ForgetSheet(initialAI: ai, preselected: ids).rmcSheet()
        case .request(let seed): RequestComposeSheet(seed: seed).rmcSheet()
        }
    }
}

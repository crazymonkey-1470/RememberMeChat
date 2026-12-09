import SwiftUI
import os
@preconcurrency import LocalAuthentication
@preconcurrency import MessageUI
@preconcurrency import UserNotifications

/// "Encrypted when your iPhone is locked: …" (phase 2, P1). Worked out by a pure function so it can be tested.
enum EncryptionStatus: Equatable {
    case simulator, noFileYet, noPasscode, protected, notProtected

    var answer: String {
        switch self {
        case .simulator: return "Can't check on Simulator"
        case .noFileYet: return "Yes, once you add data"
        case .noPasscode: return "No. Set a passcode in Settings › Face ID & Passcode"
        case .protected: return "Yes"
        case .notProtected: return "No"
        }
    }

    /// In this order: Simulator, no vault file yet, no passcode (file protection does nothing without one),
    /// then the file's own protection class.
    static func resolve(isSimulator: Bool, fileExists: Bool, hasPasscode: Bool, protection: URLFileProtection?) -> EncryptionStatus {
        if isSimulator { return .simulator }
        if !fileExists { return .noFileYet }
        if !hasPasscode { return .noPasscode }
        return protection == .complete ? .protected : .notProtected
    }
}

/// "Lock: …": what unlocks What AI Knows on this iPhone.
enum LockKind: Equatable {
    case faceID, touchID, passcodeOnly, noPasscode

    var text: String {
        switch self {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .passcodeOnly: return "Passcode only"
        case .noPasscode: return "No passcode"
        }
    }

    static func resolve(canUseDeviceOwnerAuth: Bool, biometry: LABiometryType) -> LockKind {
        guard canUseDeviceOwnerAuth else { return .noPasscode }
        switch biometry {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .passcodeOnly
        }
    }
}

/// "Reminders: …", from the notification settings.
enum ReminderPermission: Equatable {
    case allowed, notAllowed, notAsked

    var text: String {
        switch self {
        case .allowed: return "Allowed"
        case .notAllowed: return "Not allowed"
        case .notAsked: return "Not asked yet"
        }
    }

    static func resolve(_ status: UNAuthorizationStatus) -> ReminderPermission {
        switch status {
        case .notDetermined: return .notAsked
        case .denied: return .notAllowed
        default: return .allowed
        }
    }
}

/// What the Troubleshooting section shows. Read on this iPhone only; nothing leaves it.
struct TroubleshootingInfo: Equatable {
    var encryption: EncryptionStatus
    var lock: LockKind
    var reminders: ReminderPermission
    var mailSetUp: Bool

    private static let log = Logger(subsystem: "RememberMeChat", category: "troubleshooting")

    @MainActor
    static func read(vaultURL: URL?) async -> TroubleshootingInfo {
        let context = LAContext()
        var error: NSError?
        let canAuth = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        let lock = LockKind.resolve(canUseDeviceOwnerAuth: canAuth, biometry: context.biometryType)

        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif
        let fileExists = vaultURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        let protection = fileExists ? (try? vaultURL?.resourceValues(forKeys: [.fileProtectionKey]))?.fileProtection : nil
        let encryption = EncryptionStatus.resolve(isSimulator: isSimulator, fileExists: fileExists, hasPasscode: canAuth, protection: protection)
        if encryption == .notProtected {
            log.error("vault.json protection is \(protection?.rawValue ?? "none", privacy: .public), not complete")
        }

        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return TroubleshootingInfo(encryption: encryption, lock: lock,
                                   reminders: ReminderPermission.resolve(settings.authorizationStatus),
                                   mailSetUp: MFMailComposeViewController.canSendMail())
    }
}

/// Your data › About › Troubleshooting (phase 2, P1). Shown in every build.
struct TroubleshootingSection: View {
    @Environment(AppModel.self) private var model
    @State private var info: TroubleshootingInfo?
    @State private var testMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Troubleshooting", icon: "wrench.and.screwdriver")
            MetaText("Version \(AppInfo.version)")
            if let info {
                MetaText("Encrypted when your iPhone is locked: \(info.encryption.answer)")
                    .accessibilityIdentifier("encryptionLine")
                MetaText("Lock: \(info.lock.text)")
                MetaText("Reminders: \(info.reminders.text)")
                MetaText("Mail account: \(info.mailSetUp ? "Set up" : "Not set up")")
            }
            Button("Send a test reminder in 10 seconds") { Task { await sendTest() } }
                .buttonStyle(.secondary)
                .accessibilityIdentifier("testReminder")
            if let testMessage { MetaText(testMessage) }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("troubleshooting")
        .task { await refresh() }
    }

    private func refresh() async {
        info = await TroubleshootingInfo.read(vaultURL: model.realVaultURL)
    }

    private func sendTest() async {
        if await Reminders.scheduleTest() {
            testMessage = "Sent. It arrives in 10 seconds."
        } else {
            testMessage = "Reminders are off for What AI Knows. Turn them on in Settings › Notifications › What AI Knows."
        }
        await refresh()
    }
}

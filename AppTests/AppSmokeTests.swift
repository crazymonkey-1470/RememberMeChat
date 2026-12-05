import XCTest
import RMCCore
import LocalAuthentication
import UserNotifications
@testable import RememberMeChat

final class AppSmokeTests: XCTestCase {
    func testHostAppLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }

    func testAboutLinksAndDisclaimer() {
        XCTAssertEqual(AppInfo.notAffiliated, "Not affiliated with OpenAI, Anthropic, Google, SpaceXSI (formerly xAI) or Microsoft.")
        XCTAssertEqual(AppInfo.privacyPolicyURL.absoluteString, "https://crazymonkey-1470.github.io/RememberMeChat/privacy/")
        XCTAssertEqual(AppInfo.repoURL.absoluteString, "https://github.com/crazymonkey-1470/RememberMeChat")
    }
}

/// Your data › About › Troubleshooting (phase 2, P1).
final class TroubleshootingTests: XCTestCase {
    func testEncryptionAnswerOrder() {
        func answer(sim: Bool = false, file: Bool = true, passcode: Bool = true, _ p: URLFileProtection?) -> String {
            EncryptionStatus.resolve(isSimulator: sim, fileExists: file, hasPasscode: passcode, protection: p).answer
        }
        XCTAssertEqual(answer(sim: true, file: false, passcode: false, nil), "Can't check on Simulator")
        XCTAssertEqual(answer(sim: true, .complete), "Can't check on Simulator")
        XCTAssertEqual(answer(file: false, passcode: false, nil), "Yes, once you add data")
        XCTAssertEqual(answer(passcode: false, .complete), "No. Set a passcode in Settings › Face ID & Passcode")
        XCTAssertEqual(answer(.complete), "Yes")
        XCTAssertEqual(answer(.completeUntilFirstUserAuthentication), "No")
        XCTAssertEqual(answer(URLFileProtection.none), "No")
        XCTAssertEqual(answer(nil), "No")
    }

    func testLockKind() {
        XCTAssertEqual(LockKind.resolve(canUseDeviceOwnerAuth: false, biometry: .faceID).text, "No passcode")
        XCTAssertEqual(LockKind.resolve(canUseDeviceOwnerAuth: true, biometry: .faceID).text, "Face ID")
        XCTAssertEqual(LockKind.resolve(canUseDeviceOwnerAuth: true, biometry: .touchID).text, "Touch ID")
        XCTAssertEqual(LockKind.resolve(canUseDeviceOwnerAuth: true, biometry: .none).text, "Passcode only")
    }

    func testReminderPermission() {
        XCTAssertEqual(ReminderPermission.resolve(.notDetermined).text, "Not asked yet")
        XCTAssertEqual(ReminderPermission.resolve(.denied).text, "Not allowed")
        XCTAssertEqual(ReminderPermission.resolve(.authorized).text, "Allowed")
        XCTAssertEqual(ReminderPermission.resolve(.provisional).text, "Allowed")
    }

    @MainActor
    func testSimulatorReadsCantCheck() async {
        let info = await TroubleshootingInfo.read(vaultURL: nil)
        #if targetEnvironment(simulator)
        XCTAssertEqual(info.encryption, .simulator)
        #endif
    }
}

final class LaunchOptionsTests: XCTestCase {
    func testParsesEveryArgument() {
        let o = LaunchOptions.parse(["RememberMeChat", "-RMCResetState", "YES", "-RMCSample", "YES", "-RMCGradeSample", "YES",
                                     "-RMCScreen", "request-compose", "-RMCMotion", "NO", "-RMCJurisdiction", "us-nj",
                                     "-RMCDebugBoxes", "YES", "-RMCPasteFixture", "01-clean-fenced"])
        XCTAssertTrue(o.resetState)
        XCTAssertTrue(o.sample)
        XCTAssertTrue(o.gradeSample)
        XCTAssertEqual(o.screen, "request-compose")
        XCTAssertEqual(o.motion, false)
        XCTAssertEqual(o.jurisdiction, "us-nj")
        XCTAssertTrue(o.debugBoxes)
        XCTAssertEqual(o.pasteFixture, "01-clean-fenced")
    }

    func testDefaultsAndUnknownScreens() {
        let o = LaunchOptions.parse(["RememberMeChat", "-RMCScreen", "nope", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertFalse(o.resetState)
        XCTAssertFalse(o.sample)
        XCTAssertNil(o.screen)
        XCTAssertNil(o.motion)
        XCTAssertNil(o.jurisdiction)
        XCTAssertEqual(LaunchOptions.parse(["-RMCMotion", "YES"]).motion, true)
        XCTAssertEqual(LaunchOptions.parse(["-RMCSample", "no"]).sample, false)
    }

    func testEveryScreenNameIsAccepted() {
        for name in LaunchOptions.screens {
            XCTAssertEqual(LaunchOptions.parse(["-RMCScreen", name]).screen, name)
        }
        XCTAssertEqual(LaunchOptions.screens.count, 17)
    }
}

final class VaultStoreTests: XCTestCase {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("rmc-tests-\(UUID().uuidString)", isDirectory: true)
    }

    private func sample() -> Vault { SamplePerson.vault(now: Date(timeIntervalSince1970: 1_796_472_000)) }

    @MainActor
    func testFileStoreRoundTrip() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FileVaultStore(fileName: "vault.json", directory: dir)
        XCTAssertFalse(store.exists)
        XCTAssertNil(try store.load())
        let vault = sample()
        try store.save(vault, includeInBackups: true)
        XCTAssertTrue(store.exists)
        XCTAssertEqual(try store.load(), vault)
        try store.delete()
        XCTAssertFalse(store.exists)
    }

    @MainActor
    func testFileHasCompleteProtection() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FileVaultStore(fileName: "vault.json", directory: dir)
        try store.save(sample(), includeInBackups: true)
        XCTAssertTrue(FileVaultStore.writeOptions.contains(.completeFileProtection))
        XCTAssertTrue(FileVaultStore.writeOptions.contains(.atomic))
        #if targetEnvironment(simulator)
        // The simulator has no data protection keybag, so it never reports a protection class; a device does.
        #else
        let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
        XCTAssertEqual(attributes[.protectionKey] as? FileProtectionType, .complete)
        #endif
    }

    @MainActor
    func testBackupFlagFollowsTheSetting() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FileVaultStore(fileName: "vault.json", directory: dir)

        try store.save(sample(), includeInBackups: false)
        XCTAssertEqual(try excluded(store.url), true)

        try store.save(sample(), includeInBackups: true)
        XCTAssertEqual(try excluded(store.url), false)
    }

    private func excluded(_ url: URL) throws -> Bool? {
        var fresh = URL(fileURLWithPath: url.path)
        fresh.removeAllCachedResourceValues()
        return try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
    }

    @MainActor
    func testBackupDeleteRestoreIsIdentical() throws {
        let model = AppModel(launch: LaunchOptions(), realStore: InMemoryVaultStore(), sampleStore: InMemoryVaultStore())
        var vault = sample()
        SamplePerson.applyGradingScenario(to: &vault, now: Date(timeIntervalSince1970: 1_796_472_000))
        model.restore(vault)
        let original = model.vault
        let data = try model.backupData()

        model.deleteEverything()
        XCTAssertTrue(model.vault.facts.isEmpty)
        XCTAssertTrue(model.vault.imports.isEmpty)

        model.restore(try Backup.decode(data))
        XCTAssertEqual(model.vault, original)
    }

    @MainActor
    func testRelaunchKeepsTheVault() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = AppModel(launch: LaunchOptions(),
                             realStore: FileVaultStore(fileName: "vault.json", directory: dir),
                             sampleStore: FileVaultStore(fileName: "sample.json", directory: dir))
        first.restore(sample())
        first.grade(first.vault.visibleFacts[0].id, .yes)
        first.saveNow()

        let second = AppModel(launch: LaunchOptions(),
                              realStore: FileVaultStore(fileName: "vault.json", directory: dir),
                              sampleStore: FileVaultStore(fileName: "sample.json", directory: dir))
        XCTAssertFalse(second.isSample)
        XCTAssertEqual(second.vault, first.vault)
    }

    @MainActor
    func testSampleNeverMixesWithRealData() throws {
        let real = InMemoryVaultStore(sample())
        let model = AppModel(launch: LaunchOptions(), realStore: real, sampleStore: InMemoryVaultStore())
        let mine = model.vault
        model.loadSample()
        XCTAssertTrue(model.isSample)
        model.grade(model.vault.visibleFacts[0].id, .no)
        model.saveNow()
        XCTAssertEqual(real.stored, mine)
        model.clearSample()
        XCTAssertFalse(model.isSample)
        XCTAssertEqual(model.vault, mine)
    }
}

/// The cover and the lock sit in a window above every sheet (4.3).
@MainActor
final class ShieldTests: XCTestCase {
    func testCoverAndLockShowAboveSheets() {
        let model = AppModel(launch: LaunchOptions(), realStore: InMemoryVaultStore(), sampleStore: InMemoryVaultStore())
        XCTAssertNil(Shield.shared.window)

        model.isCovered = true
        Shield.shared.update(model: model)
        let window = try? XCTUnwrap(Shield.shared.window)
        XCTAssertNotNil(window)
        XCTAssertEqual(window?.isHidden, false)
        XCTAssertGreaterThan(window?.windowLevel.rawValue ?? 0, UIWindow.Level.alert.rawValue)

        model.isCovered = false
        model.isLocked = true
        Shield.shared.update(model: model)
        XCTAssertEqual(Shield.shared.window?.isHidden, false)
        XCTAssertEqual(Shield.shared.window?.isKeyWindow, true)

        model.isLocked = false
        Shield.shared.update(model: model)
        XCTAssertNil(Shield.shared.window)
        XCTAssertEqual(window?.isHidden, true)
    }
}

/// Phase 2, 6.3: the review screen's wording.
@MainActor
final class ReviewTextTests: XCTestCase {
    func item(_ paste: String, chip: String = "chatgpt", label: String = "ChatGPT") throws -> ReviewItem {
        try XCTUnwrap(ReviewItem(Importer.read(paste, pickedKey: chip, pickedLabel: label)))
    }

    func testUsualReply() throws {
        let i = try item(SamplePerson.replies().first { $0.key == "chatgpt" }!.text)
        XCTAssertEqual(i.kind, .usual)
        XCTAssertEqual(ReviewSheet.summary(i), "7 facts from ChatGPT")
        XCTAssertEqual(ReviewSheet.banners(i, registry: .shared), [])
        XCTAssertEqual(ReviewSheet.notes(i.prepared.reply), [])
    }

    func testNotesAndHasMore() throws {
        let paste = #"{"ai": "Claude", "complete": false, "facts": [{"text": "Likes jazz"}, {"text": "likes jazz."}, {"text": "Password is hunter2"}]}"#
        let i = try item(paste, chip: "claude", label: "Claude")
        XCTAssertEqual(ReviewSheet.summary(i), "1 fact from Claude")
        XCTAssertEqual(ReviewSheet.notes(i.prepared.reply),
                       ["Skipped 1 item that looked like a password, key or account number.", "Merged 1 repeat"])
        XCTAssertEqual(ReviewSheet.banners(i, registry: .shared),
                       ["Claude has more. Type continue in that chat, then paste the next reply here."])
    }

    func testPartialAndPlainListBanners() throws {
        let cut = try item("```json\n{\"ai\": \"ChatGPT\", \"facts\": [{\"text\": \"Likes jazz\"}, {\"text\": \"Plays ch")
        XCTAssertEqual(cut.kind, .partial)
        XCTAssertEqual(ReviewSheet.banners(cut, registry: .shared),
                       ["ChatGPT's reply was cut off, so only the complete items are listed. ChatGPT has more. Type continue in that chat, then paste the next reply here."])
        let damaged = try item(#"{"facts": [{"text": "Likes jazz"}, {"text": "Plays chess"} "complete": true"#)
        XCTAssertEqual(damaged.kind, .partial)
        XCTAssertEqual(ReviewSheet.banners(damaged, registry: .shared), ["Part of this reply was damaged, so check each item before adding."])
        let list = try item("I can't remember past chats, but here:\n- Likes jazz\n- Plays chess", chip: "claude", label: "Claude")
        XCTAssertEqual(list.kind, .plainList)
        let banners = ReviewSheet.banners(list, registry: .shared)
        XCTAssertEqual(banners.count, 2)
        XCTAssertTrue(banners[0].hasPrefix("Claude says it doesn't have a memory of you."))
        XCTAssertEqual(banners[1], "This reply wasn't in the usual format, so check each item before adding.")
    }

    func testFailureMessages() {
        XCTAssertEqual(AddAIScreen.message(for: .templateOnly, ai: "Gemini"),
                       "Gemini sent back the blank template instead of facts. Paste the prompt again in a new chat.")
        XCTAssertTrue(AddAIScreen.message(for: .noJSON, ai: "Grok").hasPrefix("That doesn't look like the reply."))
    }
}

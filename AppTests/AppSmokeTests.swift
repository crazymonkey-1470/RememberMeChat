import XCTest
import SwiftUI
import RMCCore
import LocalAuthentication
import UserNotifications
@testable import RememberMeChat

final class AppSmokeTests: XCTestCase {
    func testHostAppLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }

    func testAboutLinksAndDisclaimer() {
        XCTAssertEqual(AppInfo.notAffiliated, "Not affiliated with OpenAI, Anthropic, Google, SpaceXSI (formerly xAI), Microsoft or Meta.")
        XCTAssertEqual(AppInfo.privacyPolicyURL.absoluteString, "https://whataiknows.app/privacy/")
        XCTAssertEqual(AppInfo.supportURL.absoluteString, "https://whataiknows.app/support/")
        XCTAssertEqual(AppInfo.supportEmail, "support@whataiknows.app")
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
        // 20, plus the Profile tab and its pages (Dec 10 2026): you, timeline, sensitive, compare, facts, changes;
        // and a new request at its first step (request-details).
        XCTAssertEqual(LaunchOptions.screens.count, 27)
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

    /// fix/trust 2a: a vault saved before the fix kept each whole paste. Loading it rewrites the file without them.
    @MainActor
    func testLoadingAnOldVaultTakesThePastesOffTheDisk() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Backup.encodeVault(sample())) as? [String: Any])
        var imports = try XCTUnwrap(json["imports"] as? [[String: Any]])
        imports[0]["rawText"] = "Keeps falcons on weekends"
        json["imports"] = imports
        let url = dir.appendingPathComponent("vault.json")
        try JSONSerialization.data(withJSONObject: json).write(to: url)

        let store = FileVaultStore(fileName: "vault.json", directory: dir)
        XCTAssertEqual(try store.load()?.facts.count, sample().facts.count)
        let onDisk = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        XCTAssertFalse(onDisk.contains("falcons"))
        XCTAssertFalse(onDisk.contains("rawText"))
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

/// Phase 2, P3: WCAG 2 contrast of the v1 9.1 tokens. Text pairs need 4.5:1, AI dots 3:1 on surface.
/// Each color is resolved in Dark and in Light on purpose, so the result never depends on the simulator's own mode.
@MainActor
final class ContrastTests: XCTestCase {
    static let modes: [UIUserInterfaceStyle] = [.dark, .light]

    func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    func ratio(_ a: Color, _ b: Color, _ style: UIUserInterfaceStyle) -> Double {
        let (la, lb) = (luminance(a, style), luminance(b, style))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    func testTheTwoModesResolveDifferently() {
        XCTAssertLessThan(luminance(Tok.ground, .dark), 0.02)
        XCTAssertGreaterThan(luminance(Tok.ground, .light), 0.9)
    }

    func testReferenceRatios() {
        let pairs: [(String, Color, Color, dark: Double, light: Double)] = [
            ("text on ground", Tok.text, Tok.ground, 16.09, 14.95),
            ("text on surface", Tok.text, Tok.surface, 14.85, 15.62),
            ("muted on ground", Tok.muted, Tok.ground, 8.93, 5.62),
            ("muted on surface", Tok.muted, Tok.surface, 8.24, 5.87),
            ("text on raised", Tok.text, Tok.raised, 13.75, 16.18),
            ("muted on raised", Tok.muted, Tok.raised, 7.63, 6.08),
            ("danger on raised", Tok.danger, Tok.raised, 7.09, 5.90),
            ("guessText on guessBg", Tok.guessText, Tok.guessBg, 8.43, 5.36),
            ("danger on surface", Tok.danger, Tok.surface, 7.65, 5.70),
            ("Claude dot on surface", Tok.ai("claude"), Tok.surface, 6.30, 5.55),
            ("Gemini dot on surface", Tok.ai("gemini"), Tok.surface, 6.31, 5.47),
        ]
        for (name, foreground, background, dark, light) in pairs {
            XCTAssertEqual(rounded(ratio(foreground, background, .dark)), dark, "\(name), dark")
            XCTAssertEqual(rounded(ratio(foreground, background, .light)), light, "\(name), light")
        }
    }

    func testEveryTextPairAndDotMeetsTheMinimum() {
        let textPairs: [(String, Color, Color)] = [
            ("text/ground", Tok.text, Tok.ground), ("text/surface", Tok.text, Tok.surface),
            ("heading/ground", Tok.heading, Tok.ground), ("muted/ground", Tok.muted, Tok.ground),
            ("muted/surface", Tok.muted, Tok.surface), ("guessText/guessBg", Tok.guessText, Tok.guessBg),
            ("guessText/ground", Tok.guessText, Tok.ground), ("danger/surface", Tok.danger, Tok.surface),
            ("text/raised", Tok.text, Tok.raised), ("muted/raised", Tok.muted, Tok.raised),
            ("danger/raised", Tok.danger, Tok.raised), ("guessText/raised", Tok.guessText, Tok.raised),
            ("onHeading/heading", Tok.onHeading, Tok.heading), ("muted/disabledFill", Tok.muted, Tok.disabledFill),
        ]
        for style in Self.modes {
            let mode = style == .dark ? "dark" : "light"
            for (name, foreground, background) in textPairs {
                XCTAssertGreaterThanOrEqual(ratio(foreground, background, style), 4.5, "\(name), \(mode)")
            }
            for service in ServiceRegistry.shared.services {
                XCTAssertGreaterThanOrEqual(ratio(Tok.ai(service.key), Tok.surface, style), 3, "\(service.key), \(mode)")
                // An AI's color is also the big number on the map's first tile when that AI is picked.
                XCTAssertGreaterThanOrEqual(ratio(Tok.ai(service.key), Tok.raised, style), 3, "\(service.key), \(mode)")
                XCTAssertGreaterThanOrEqual(ratio(Tok.ai(service.key), Tok.ground, style), 3, "\(service.key), \(mode)")
            }
        }
    }
}

#if DEBUG // The share fixture and PasteFixtures are debug-only; the Release behavior test builds this target too.
/// Phase 2, S1: replies shared from another app.
@MainActor
final class ShareTests: XCTestCase {
    func testLaunchOptionParses() {
        XCTAssertEqual(LaunchOptions.parse(["-RMCShareFixture", "19-nested-data"]).shareFixture, "19-nested-data")
        XCTAssertNil(LaunchOptions.parse([]).shareFixture)
    }

    func testTheReplyPicksTheAIItNames() throws {
        let registry = ServiceRegistry.shared
        XCTAssertEqual(AddAIScreen.namedAI(in: try XCTUnwrap(PasteFixtures.all["19-nested-data"]), registry: registry), "claude")
        XCTAssertEqual(AddAIScreen.namedAI(in: try XCTUnwrap(PasteFixtures.all["01-clean-fenced"]), registry: registry), "chatgpt")
        XCTAssertNil(AddAIScreen.namedAI(in: try XCTUnwrap(PasteFixtures.all["42-bulleted-list"]), registry: registry))
    }

    func testASharedReplyIsTakenOnceAndOpensAdd() {
        let model = AppModel(launch: LaunchOptions.parse(["-RMCResetState", "YES", "-RMCShareFixture", "01-clean-fenced"]))
        XCTAssertNotNil(model.shareStore)
        model.takeSharedReply()
        XCTAssertEqual(model.tab, .add)
        XCTAssertEqual(model.sharedReply, PasteFixtures.all["01-clean-fenced"])
        model.sharedReply = nil
        model.takeSharedReply()
        XCTAssertNil(model.sharedReply, "a share is offered once")
    }

    func testDeleteEverythingDropsAPendingShare() throws {
        let model = AppModel(launch: LaunchOptions.parse(["-RMCResetState", "YES", "-RMCShareFixture", "01-clean-fenced"]))
        XCTAssertTrue(try XCTUnwrap(model.shareStore).hasPending)
        model.deleteEverything()
        XCTAssertFalse(try XCTUnwrap(model.shareStore).hasPending)
    }
}
#endif

import Foundation
import RMCCore

/// Where a vault lives.
@MainActor
protocol VaultStore: AnyObject {
    /// Nil when nothing has been saved yet.
    func load() throws -> Vault?
    func save(_ vault: Vault, includeInBackups: Bool) throws
    func delete() throws
    var exists: Bool { get }
    /// Deletes everything this store wrote (its file and any unreadable copies set aside), then looks again.
    /// Returns the names of any files still there.
    func wipe() -> [String]
}

/// A JSON file in Application Support/RememberMeChat, written atomically with complete file protection.
@MainActor
final class FileVaultStore: VaultStore {
    /// Atomic, with complete file protection: the file can't be read while the iPhone is locked.
    nonisolated static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtection]

    let url: URL

    init(fileName: String, directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RememberMeChat", isDirectory: true)
        url = base.appendingPathComponent(fileName)
    }

    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    func load() throws -> Vault? {
        guard exists else { return nil }
        let data = try Data(contentsOf: url)
        let vault = try Backup.decodeVault(data)
        // A vault saved before fix/trust kept each whole paste. Reading it drops them; writing it back at once takes
        // them off the disk too. If this write fails, the next save does it.
        if Backup.hasStoredPastes(data) { try? save(vault, includeInBackups: vault.settings.includeInBackups) }
        return vault
    }

    func save(_ vault: Vault, includeInBackups: Bool) throws {
        let data = try Backup.encodeVault(vault)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: Self.writeOptions)
        // An atomic write replaces the file, so the backup flag is set again after every save.
        var fileURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = !includeInBackups
        try fileURL.setResourceValues(values)
    }

    func delete() throws {
        if exists { try FileManager.default.removeItem(at: url) }
    }

    func wipe() -> [String] {
        let fm = FileManager.default
        let name = url.lastPathComponent
        let mine = { (item: URL) -> Bool in
            item.lastPathComponent == name || (item.lastPathComponent.hasPrefix("unreadable-") && item.lastPathComponent.hasSuffix("-" + name))
        }
        let listed = { ((try? fm.contentsOfDirectory(at: self.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? []).filter(mine) }
        for item in listed() { try? fm.removeItem(at: item) }
        return listed().map(\.lastPathComponent).sorted()
    }

    /// Moves an unreadable file aside so it's never overwritten, and returns where it went.
    func quarantine() -> URL? {
        let aside = url.deletingLastPathComponent().appendingPathComponent("unreadable-\(Int(Date().timeIntervalSince1970))-\(url.lastPathComponent)")
        return (try? FileManager.default.moveItem(at: url, to: aside)) != nil ? aside : nil
    }
}

/// Keeps the vault in memory: for previews, UI tests and screenshots.
@MainActor
final class InMemoryVaultStore: VaultStore {
    private(set) var stored: Vault?
    init(_ vault: Vault? = nil) { stored = vault }
    var exists: Bool { stored != nil }
    func load() throws -> Vault? { stored }
    func save(_ vault: Vault, includeInBackups: Bool) throws { stored = vault }
    func delete() throws { stored = nil }
    func wipe() -> [String] { stored = nil; return [] }
}

#if DEBUG
/// A saved map that's there but can't be read: `-RMCUnreadableMap yes`, for UI tests. Never written to.
@MainActor
final class UnreadableVaultStore: VaultStore {
    struct Unreadable: Error {}
    var exists: Bool { true }
    func load() throws -> Vault? { throw Unreadable() }
    func save(_ vault: Vault, includeInBackups: Bool) throws { throw Unreadable() }
    func delete() throws { throw Unreadable() }
    func wipe() -> [String] { [] }
}
#endif

import Foundation

public struct BackupError: Error, Equatable, Sendable, LocalizedError {
    public static let message = "That file isn't a What AI Knows backup."
    public var errorDescription: String? { BackupError.message }
}

/// Backup files: `{"rmc_backup": 1, "exportedAt": "…", "vault": {…}}`.
public enum Backup {
    private struct File: Codable {
        var rmc_backup: Int
        var exportedAt: String
        var vault: Vault
    }

    /// Encoder for the vault file and backups. Dates are stored as seconds since 2001 so they round-trip exactly.
    public static func encoder(pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return e
    }

    public static func decoder() -> JSONDecoder { JSONDecoder() }

    /// "What AI Knows backup 2026-12-05.json" (the name people see in Files)
    public static func fileName(date: Date, timeZone: TimeZone = .current) -> String {
        "What AI Knows backup \(DateText.ymd(date, timeZone: timeZone)).json"
    }

    /// "What AI Knows 2026-12-05.md", the Markdown export.
    public static func markdownFileName(date: Date, timeZone: TimeZone = .current) -> String {
        "What AI Knows \(DateText.ymd(date, timeZone: timeZone)).md"
    }

    public static func encode(_ vault: Vault, exportedAt: Date) throws -> Data {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        var clean = vault
        clean.purgeDeleted()
        return try encoder(pretty: true).encode(File(rmc_backup: 1, exportedAt: iso.string(from: exportedAt), vault: clean))
    }

    /// Rejects files without `rmc_backup: 1`, vaults with `schema > 1`, anything that fails to decode and vaults that
    /// don't hold together (see `checked`).
    public static func decode(_ data: Data) throws(BackupError) -> Vault {
        guard let top = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .number(let marker)? = top["rmc_backup"], marker == 1,
              case .number(let schema)? = top["vault"]?["schema"], schema <= 1,
              let file = try? decoder().decode(File.self, from: data),
              var vault = checked(file.vault) else {
            throw BackupError()
        }
        vault.purgeDeleted()
        return vault
    }

    /// The vault if it holds together, so a damaged or hand-edited backup can't replace good data: every fact is
    /// filed under its own id, that id comes from its key, no two facts share a key, no fact is blank and no two imports
    /// share an id. The one thing repaired is an insertion counter that would give a new fact an order already used.
    public static func checked(_ vault: Vault) -> Vault? {
        func holds(_ facts: [String: Fact]) -> Bool {
            var keys = Set<String>()
            return facts.allSatisfy { id, fact in
                id == fact.id && !fact.key.isEmpty && fact.id == Normalize.factId(forKey: fact.key)
                    && !fact.text.allSatisfy(\.isWhitespace) && keys.insert(fact.key).inserted
            }
        }
        guard holds(vault.facts), holds(vault.mergeUndo ?? [:]),
              Set(vault.imports.map(\.id)).count == vault.imports.count else { return nil }
        var v = vault
        let orders = v.facts.values.map(\.order) + (v.mergeUndo ?? [:]).values.map(\.order)
        let lowest = (orders.max() ?? -1) + 1
        if v.nextOrder < lowest { v.nextOrder = lowest }
        return v
    }

    /// The vault file written to Application Support.
    public static func encodeVault(_ vault: Vault) throws -> Data { try encoder().encode(vault) }

    public static func decodeVault(_ data: Data) throws -> Vault { try decoder().decode(Vault.self, from: data) }

    /// True for a vault or backup saved before fix/trust, when each import kept its whole paste (`rawText`).
    /// Decoding drops it; the app writes such a vault straight back so it's gone from the disk too.
    public static func hasStoredPastes(_ data: Data) -> Bool { data.range(of: Data(#""rawText""#.utf8)) != nil }
}

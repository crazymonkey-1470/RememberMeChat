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
        return try encoder(pretty: true).encode(File(rmc_backup: 1, exportedAt: iso.string(from: exportedAt), vault: vault))
    }

    /// Rejects files without `rmc_backup: 1`, vaults with `schema > 1` and anything that fails to decode.
    public static func decode(_ data: Data) throws(BackupError) -> Vault {
        guard let top = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .number(let marker)? = top["rmc_backup"], marker == 1,
              case .number(let schema)? = top["vault"]?["schema"], schema <= 1,
              let file = try? decoder().decode(File.self, from: data) else {
            throw BackupError()
        }
        return file.vault
    }

    /// The vault file written to Application Support.
    public static func encodeVault(_ vault: Vault) throws -> Data { try encoder().encode(vault) }

    public static func decodeVault(_ data: Data) throws -> Vault { try decoder().decode(Vault.self, from: data) }

    /// True for a vault or backup saved before fix/trust, when each import kept its whole paste (`rawText`).
    /// Decoding drops it; the app writes such a vault straight back so it's gone from the disk too.
    public static func hasStoredPastes(_ data: Data) -> Bool { data.range(of: Data(#""rawText""#.utf8)) != nil }
}

import Foundation

/// A reply shared to What AI Knows from another app (phase 2, S1). The share extension saves it in the App
/// Group container; the app takes it the next time it becomes active and opens "Review before adding".
/// At most one share is pending: a newer one replaces it. Nothing here touches the network.
///
/// The share extension compiles this file on its own (it doesn't link RMCCore), so it uses Foundation only.
public struct PendingShareStore: Sendable {
    /// The Info.plist key that holds the App Group ID (`group.$(BUNDLE_ID)`) in the app and the extension.
    public static let groupInfoKey = "RMCAppGroup"
    /// Longer than any real reply; a bigger share is refused rather than cut.
    public static let maxBytes = 1_000_000

    public enum SaveError: Error, Equatable {
        case empty, tooLong
    }

    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("pending-share.txt")
    }

    /// The store in the App Group named in the main bundle's Info.plist, or nil if the group isn't available.
    public static func appGroup(bundle: Bundle = .main) -> PendingShareStore? {
        #if canImport(Darwin)
        guard let id = bundle.object(forInfoDictionaryKey: groupInfoKey) as? String, !id.isEmpty,
              let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else { return nil }
        return PendingShareStore(directory: directory)
        #else
        return nil
        #endif
    }

    /// Saves the shared text, replacing any earlier share. The file is readable only while the device is
    /// unlocked, and it's left out of iPhone backups.
    public func save(_ text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SaveError.empty }
        let data = Data(text.utf8)
        guard data.count <= Self.maxBytes else { throw SaveError.tooLong }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        var url = fileURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        #else
        try data.write(to: fileURL, options: .atomic)
        #endif
    }

    /// Returns the pending share and deletes it, so it's offered once.
    public func take() -> String? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        clear()
        let text = String(decoding: data, as: UTF8.self)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    public var hasPending: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    /// Deletes any pending share ("Delete everything" calls this).
    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

extension PendingShareStore {
    /// True when what was shared is only a web link (an AI's "share chat" button, say), not a reply's text.
    /// The extension can't open links and shouldn't: it has no network code, and a share link makes the chat public.
    public static func isOnlyALink(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: \.isWhitespace) else { return false }
        let lower = t.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.")
    }

    /// One shared attachment, as the share sheet describes it.
    public struct Attachment: Sendable, Equatable {
        public var isText: Bool
        public var isLink: Bool
        public init(isText: Bool, isLink: Bool) { self.isText = isText; self.isLink = isLink }
    }

    /// Where the extension should read the shared reply from.
    public enum Source: Sendable, Equatable {
        /// The attachment at this index holds the text.
        case attachment(Int)
        /// The share's own content text.
        case contentText(String)
        /// Only a link was shared.
        case linkOnly
        case nothing
    }

    /// Picks the shared text. A link counts as a link even when it comes with a line of text: Safari shares a
    /// page as a link attachment with the page title as the content text. A reply runs over several lines, so
    /// content text with a line break is still read.
    public static func source(of attachments: [Attachment], contentText: String?) -> Source {
        if let index = attachments.firstIndex(where: { $0.isText && !$0.isLink }) { return .attachment(index) }
        let hasLink = attachments.contains(where: \.isLink)
        let text = contentText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !text.isEmpty, !hasLink || text.contains(where: \.isNewline) { return .contentText(contentText ?? text) }
        return hasLink ? .linkOnly : .nothing
    }

    /// The text in a loaded share item, whichever form the sharing app gave it: a string, attributed text,
    /// UTF-8 or UTF-16 bytes, or a text file it handed over. A web link is never fetched.
    public static func text(fromItem item: Any?) -> String? {
        switch item {
        case let string as String:
            return string
        case let attributed as NSAttributedString:
            return attributed.string
        case let data as Data:
            return text(from: data)
        case let url as URL where url.isFileURL:
            return (try? Data(contentsOf: url)).flatMap(text(from:))
        default:
            return nil
        }
    }

    private static func text(from data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        let hasBOM = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        return hasBOM ? String(data: data, encoding: .utf16) : nil
    }

    /// What the extension says when it gets a link.
    public static let linkTitle = "That's a link"
    public static let linkMessage = "What AI Knows needs the reply's words, not a link to the chat. In the AI app, press and hold the reply, copy its text, then paste it in What AI Knows. Its share-link button can make the chat public."
}


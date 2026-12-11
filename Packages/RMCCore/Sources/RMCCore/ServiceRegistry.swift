import Foundation

/// Loads bundled resource files.
enum Resources {
    static func url(_ name: String, _ ext: String, _ folder: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: ext, subdirectory: folder)
            ?? Bundle.module.url(forResource: name, withExtension: ext)
    }

    static func data(_ name: String, _ ext: String, _ folder: String) -> Data {
        guard let url = url(name, ext, folder), let data = try? Data(contentsOf: url) else {
            fatalError("Missing bundled resource \(folder)/\(name).\(ext)")
        }
        return data
    }

    static func text(_ name: String, _ ext: String, _ folder: String) -> String {
        String(decoding: data(name, ext, folder), as: UTF8.self)
    }
}

public struct SourceLink: Codable, Sendable, Equatable, Hashable {
    public var title: String
    public var url: String
}

public struct ServiceControls: Codable, Sendable, Equatable {
    public var memory: String
    public var chats: String
    public var training: String
    public var privateMode: String?
    public var export: String
}

public struct ServiceRequestInfo: Codable, Sendable, Equatable {
    public var channel: String          // email, form or manual
    public var email: String?
    public var portal: String?
    public var steps: String
    public var caveat: String
}

public struct ServiceInfo: Codable, Sendable, Equatable, Identifiable {
    public var key: String
    public var label: String
    public var company: String
    public var color: String
    /// The same AI's color in light mode: darker, so its dots keep 3:1 against the light background.
    public var colorLight: String?
    public var match: [String]
    public var website: String
    public var gist: String
    public var memory: String
    public var theirCopy: String
    public var models: String
    public var controls: ServiceControls
    public var request: ServiceRequestInfo
    public var sources: [SourceLink]
    /// Where this AI keeps more, for the "Get more" follow-up prompt; nil for a generic one.
    public var more: String?
    /// An extra paragraph for this AI's first prompt, telling it where to look (Andrew, Dec 11: Claude and Gemini said
    /// much less than ChatGPT). Nil for the plain prompt.
    public var ask: String?
    /// One line on Add an AI about a setting that decides how much this AI can see. Nil for none.
    public var tip: String?

    public var id: String { key }
}

public struct Layer: Codable, Sendable, Equatable {
    public var title: String
    public var text: String
}

public struct GeneralInfo: Codable, Sendable, Equatable {
    public var layers: [Layer]
    public var sources: [SourceLink]
}

struct ServicesFile: Codable, Sendable {
    var schema: Int
    var lastVerified: String
    var note: String
    var matchOrder: [String]
    var general: GeneralInfo
    var services: [ServiceInfo]
}

/// The AI services from services.json: name matching, labels, colors and company facts.
public struct ServiceRegistry: Sendable {
    public let lastVerified: String
    public let note: String
    public let general: GeneralInfo
    public let services: [ServiceInfo]      // includes "other" last
    public let matchOrder: [String]

    public static let shared: ServiceRegistry = {
        do { return try ServiceRegistry(data: Resources.data("services", "json", "data")) }
        catch { fatalError("services.json doesn't decode: \(error)") }
    }()

    public init(data: Data) throws {
        let file = try JSONDecoder().decode(ServicesFile.self, from: data)
        lastVerified = file.lastVerified
        note = file.note
        general = file.general
        services = file.services
        matchOrder = file.matchOrder
    }

    /// The known services (everything except the "other" fallback), in file order.
    public var known: [ServiceInfo] { services.filter { $0.key != "other" } }

    public var other: ServiceInfo { services.first { $0.key == "other" }! }

    /// The service entry for a key; `other:<slug>` keys get the "other" entry.
    public func info(for key: String) -> ServiceInfo {
        services.first { $0.key == key } ?? other
    }

    public func isKnown(_ key: String) -> Bool { known.contains { $0.key == key } }

    /// Matches a name an AI gave itself (or one picked on screen) to a key and label.
    /// Known services are tested in `matchOrder`; anything else becomes `other:<slug>`.
    public func match(_ rawName: String) -> (key: String, label: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        for key in matchOrder {
            guard let service = services.first(where: { $0.key == key }) else { continue }
            for pattern in service.match {
                if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                   regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil {
                    return (service.key, service.label)
                }
            }
        }
        let slug = ServiceRegistry.slug(name)
        return ("other:\(slug.isEmpty ? "ai" : slug)", name.isEmpty ? "Other AI" : name)
    }

    /// Lowercase; runs of non-alphanumerics become "-", trimmed of leading and trailing dashes.
    public static func slug(_ name: String) -> String {
        var out = ""
        var pendingDash = false
        for scalar in name.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                if pendingDash && !out.isEmpty { out.append("-") }
                pendingDash = false
                out.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
        }
        return out
    }

    /// The AI's display label. `other:` keys need the label the person or AI gave, so pass it when known.
    public func label(for key: String, fallback: String? = nil) -> String {
        if isKnown(key) { return info(for: key).label }
        return fallback ?? key.replacingOccurrences(of: "other:", with: "").capitalized
    }

    public func color(for key: String) -> String { info(for: key).color }

    /// The AI's color in light mode (its dark-mode color if the file gives none).
    public func colorLight(for key: String) -> String { info(for: key).colorLight ?? info(for: key).color }

    /// The company name, or the AI's own label for `other:` keys (whose company is unknown).
    public func company(for key: String, label: String? = nil) -> String {
        let c = info(for: key).company
        return c.isEmpty ? (label ?? self.label(for: key)) : c
    }
}

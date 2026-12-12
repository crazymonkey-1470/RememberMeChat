import Foundation

/// Launch arguments for UI tests and screenshots (section 4.3). Ignored in Release builds.
struct LaunchOptions: Equatable, Sendable {
    var resetState = false
    var sample = false
    var gradeSample = false
    var screen: String?
    /// Nil when not given; false turns animation off.
    var motion: Bool?
    var jurisdiction: String?
    var debugBoxes = false
    /// `-RMCPasteFixture 01-clean-fenced`: fills the Add screen's paste box (phase 2, 6.5).
    var pasteFixture: String?
    /// `-RMCShareFixture 01-clean-fenced`: starts as if that reply had been shared from another app (S1).
    var shareFixture: String?
    /// `-RMCAppearance light` or `dark`: that mode for this launch only, whatever the iPhone or Settings say.
    var appearance: String?
    /// `-RMCUnreadableMap yes`: the saved map can't be read (for testing "Clear sample" with a damaged map).
    var unreadableMap = false

    static let screens = ["map", "map-claude", "detail", "add", "grade", "card", "profile", "data", "forget", "privacy",
                          "facts-chatgpt", "request-compose", "requests", "rights", "report-card", "about", "review",
                          "reveal", "settings-check", "request-draft", "you", "timeline", "sensitive", "compare", "facts",
                          "changes", "request-details"]

    static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        var i = 0
        func yes(_ value: String) -> Bool { ["yes", "true", "1"].contains(value.lowercased()) }
        while i < arguments.count {
            let arg = arguments[i]
            let value = i + 1 < arguments.count ? arguments[i + 1] : ""
            switch arg {
            case "-RMCResetState": options.resetState = yes(value); i += 1
            case "-RMCSample": options.sample = yes(value); i += 1
            case "-RMCGradeSample": options.gradeSample = yes(value); i += 1
            case "-RMCScreen": options.screen = screens.contains(value) ? value : nil; i += 1
            case "-RMCMotion": options.motion = yes(value); i += 1
            case "-RMCJurisdiction": options.jurisdiction = value.isEmpty ? nil : value; i += 1
            case "-RMCDebugBoxes": options.debugBoxes = yes(value); i += 1
            case "-RMCPasteFixture": options.pasteFixture = value.isEmpty ? nil : value; i += 1
            case "-RMCShareFixture": options.shareFixture = value.isEmpty ? nil : value; i += 1
            case "-RMCAppearance": options.appearance = ["light", "dark"].contains(value.lowercased()) ? value.lowercased() : nil; i += 1
            case "-RMCUnreadableMap": options.unreadableMap = yes(value); i += 1
            default: break
            }
            i += 1
        }
        return options
    }

    static var current: LaunchOptions {
        #if DEBUG
        return parse(ProcessInfo.processInfo.arguments)
        #else
        return LaunchOptions()
        #endif
    }
}

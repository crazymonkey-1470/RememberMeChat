import SwiftUI
import RMCCore

extension Color {
    /// A color from 0xRRGGBB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// A color from "#RRGGBB"; gray when the string isn't valid.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        self.init(hex: UInt32(cleaned, radix: 16) ?? 0xB8C2D0)
    }
}

/// Design tokens (section 9.1).
enum Tok {
    static let ground = Color(hex: 0x0D1117)
    static let surface = Color(hex: 0x141A23)
    /// Cards and tiles: one step above `surface`, so a card stands out on the ground and inside a sheet alike.
    static let raised = Color(hex: 0x1A212C)
    static let border = Color(hex: 0x232B38)
    static let pillBorder = Color(hex: 0x2A3342)
    static let divider = Color(hex: 0x1C2430)
    static let text = Color(hex: 0xE8EDF4)
    static let heading = Color(hex: 0xF2F5F9)
    static let onHeading = Color(hex: 0x0D1117)
    static let muted = Color(hex: 0xA9B3C1)
    static let guessBg = Color(hex: 0x3A2A12)
    static let guessText = Color(hex: 0xF5C26B)
    static let danger = Color(hex: 0xFF8A80)
    /// The grading card's tint and stamp as it's swiped right ("Right") and left ("Wrong").
    static let yes = Color(hex: 0x7BE3A8)
    static let no = Color(hex: 0xFF8A80)
    static let net = Color(hex: 0x7F93B0)
    static let web = Color(hex: 0xA9B8CC)
    static let thread = Color(hex: 0xC9D4E3)

    /// An AI's color from services.json.
    static func ai(_ key: String) -> Color { Color(hex: ServiceRegistry.shared.color(for: key)) }
}

/// Type (section 9.2). Space Grotesk 500 for headings, Inter 400 and 500 for everything else.
enum Typo {
    static let grotesk = "SpaceGroteskLight-Medium"
    static let interRegular = "Inter-Regular"
    static let interMedium = "Inter-Medium"

    static let wordmark = Font.custom(grotesk, size: 12, relativeTo: .caption)
    static let h1 = Font.custom(grotesk, size: 24, relativeTo: .title2)
    static let h2 = Font.custom(grotesk, size: 17, relativeTo: .headline)
    static let you = Font.custom(grotesk, size: 15, relativeTo: .body)
    static let cardFact = Font.custom(grotesk, size: 22, relativeTo: .title3)
    /// Headline numbers in stat tiles.
    static let stat = Font.custom(grotesk, size: 28, relativeTo: .title)
    /// Numbers inside a line of text (the map's summary).
    static let statInline = Font.custom(grotesk, size: 22, relativeTo: .title2)

    static let body = Font.custom(interRegular, size: 15, relativeTo: .body)
    static let bodyMedium = Font.custom(interMedium, size: 15, relativeTo: .body)
    static let row = Font.custom(interRegular, size: 15, relativeTo: .body)
    static let chip = Font.custom(interMedium, size: 13, relativeTo: .footnote)
    static let chipCount = Font.custom(interRegular, size: 13, relativeTo: .footnote)
    static let meta = Font.custom(interRegular, size: 14, relativeTo: .subheadline)
    static let metaMedium = Font.custom(interMedium, size: 14, relativeTo: .subheadline)
    static let tag = Font.custom(interMedium, size: 12, relativeTo: .caption)
    static let mono = Font.system(.footnote, design: .monospaced)

    /// Fixed-size fonts for share cards (rendered at 360×450 pt, scale 3).
    static func cardGrotesk(_ px: CGFloat) -> Font { Font.custom(grotesk, fixedSize: px / 3) }
    static func cardInter(_ px: CGFloat, medium: Bool = false) -> Font { Font.custom(medium ? interMedium : interRegular, fixedSize: px / 3) }
}

import SwiftUI
import UIKit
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
        self.init(hex: Color.hexValue(hex))
    }

    /// One color for dark mode and one for light mode; iOS picks by the mode in effect, so every screen follows the
    /// iPhone's setting or the choice in Settings (light mode, Dec 11 2026).
    init(dark: UInt32, light: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .light ? light : dark)
        })
    }

    /// "#RRGGBB" as 0xRRGGBB; gray when the string isn't valid.
    static func hexValue(_ hex: String) -> UInt32 {
        UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16) ?? 0xB8C2D0
    }
}

extension UIColor {
    /// A color from 0xRRGGBB.
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Design tokens (section 9.1), each with its dark value (the original design) and its light value.
/// Light values keep text at 4.5:1 or more on the ground, surface and cards (DECISIONS, Dec 11).
enum Tok {
    static let ground = Color(dark: 0x0D1117, light: 0xF4F6F9)
    static let surface = Color(dark: 0x141A23, light: 0xFAFBFC)
    /// Cards and tiles: one step above `surface`, so a card stands out on the ground and inside a sheet alike.
    static let raised = Color(dark: 0x1A212C, light: 0xFFFFFF)
    static let border = Color(dark: 0x232B38, light: 0xDCE2EA)
    static let pillBorder = Color(dark: 0x2A3342, light: 0xC3CCD8)
    /// A disabled primary button's fill. Dark is `pillBorder`, as in build 3. Light is `border`, so muted text keeps
    /// 4.5:1 (on light `pillBorder` it was 3.7:1).
    static let disabledFill = Color(dark: 0x2A3342, light: 0xDCE2EA)
    static let divider = Color(dark: 0x1C2430, light: 0xE4E8EE)
    static let text = Color(dark: 0xE8EDF4, light: 0x1A212C)
    static let heading = Color(dark: 0xF2F5F9, light: 0x0D1117)
    static let onHeading = Color(dark: 0x0D1117, light: 0xFFFFFF)
    static let muted = Color(dark: 0xA9B3C1, light: 0x586374)
    static let guessBg = Color(dark: 0x3A2A12, light: 0xFBEBC6)
    static let guessText = Color(dark: 0xF5C26B, light: 0x8A5300)
    static let danger = Color(dark: 0xFF8A80, light: 0xC0262D)
    /// The grading card's tint and stamp as it's swiped right ("Right") and left ("Wrong").
    static let yes = Color(dark: 0x7BE3A8, light: 0x1A7F4B)
    static let no = Color(dark: 0xFF8A80, light: 0xC0262D)
    static let net = Color(dark: 0x7F93B0, light: 0x5C6F8C)
    static let web = Color(dark: 0xA9B8CC, light: 0x6A7B93)
    static let thread = Color(dark: 0xC9D4E3, light: 0x46556B)

    /// An AI's color from services.json: `color` in dark mode, the darker `colorLight` in light mode.
    static func ai(_ key: String) -> Color {
        let registry = ServiceRegistry.shared
        return Color(dark: Color.hexValue(registry.color(for: key)), light: Color.hexValue(registry.colorLight(for: key)))
    }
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

// Draws the website's 1200×630 share image (Open Graph and Twitter card) in the site's theme.
// Usage (on a Mac): swift scripts/make-og-image.swift site/assets/og-image.png
// Fonts come from App/Resources/Fonts. Nothing is downloaded.
import AppKit
import CoreText

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "site/assets/og-image.png"
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
for name in ["SpaceGrotesk-Medium", "Inter-Regular", "Inter-Medium"] {
    let url = root.appendingPathComponent("App/Resources/Fonts/\(name).ttf")
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}

let W = 1200, H = 630
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
let ground = rgb(0x05080C), green = rgb(0x3DFF8F), cyan = rgb(0x2FE3FF), orange = rgb(0xFF9F43), magenta = rgb(0xFF4FD8)

// Ground
ground.setFill()
ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

// Faint rain of the app's own words (fixed pattern, so the image is the same every time)
let words = ["likes", "lives_in", "remembered", "forgot", "0x3f", "stated", "inferred", "works_at", "0x7a", "prefers", "asked", "0x1c"]
let mono = NSFont.monospacedSystemFont(ofSize: 17, weight: .regular)
var seed: UInt64 = 7
func next() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) }
for col in 0..<30 {
    let x = CGFloat(col) * 40 + 8
    var y = CGFloat(H) - CGFloat(next() % 200)
    while y > 180 {
        let w = words[next() % words.count]
        for (i, ch) in w.enumerated() {
            let alpha = 0.06 + 0.10 * Double((next() % 10)) / 10
            NSAttributedString(string: String(ch), attributes: [.font: mono, .foregroundColor: green.withAlphaComponent(alpha)])
                .draw(at: CGPoint(x: x, y: y - CGFloat(i) * 19))
        }
        y -= CGFloat(w.count) * 19 + CGFloat(30 + next() % 60)
    }
}

// Perspective grid to a horizon
let horizon: CGFloat = 170
ctx.setLineWidth(1.2)
for i in -14...14 {
    let bottomX = 600 + CGFloat(i) * 120
    ctx.setStrokeColor(cyan.withAlphaComponent(0.35).cgColor)
    ctx.move(to: CGPoint(x: 600 + CGFloat(i) * 18, y: horizon))
    ctx.addLine(to: CGPoint(x: bottomX, y: -40))
    ctx.strokePath()
}
for j in 0..<9 {
    let t = pow(CGFloat(j) / 8, 2)
    let y = horizon - t * (horizon + 40)
    ctx.setStrokeColor(cyan.withAlphaComponent(0.12 + 0.3 * t).cgColor)
    ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: CGFloat(W), y: y)); ctx.strokePath()
}
// Horizon glow
ctx.setShadow(offset: .zero, blur: 18, color: orange.cgColor)
ctx.setStrokeColor(orange.cgColor); ctx.setLineWidth(2)
ctx.move(to: CGPoint(x: 0, y: horizon)); ctx.addLine(to: CGPoint(x: CGFloat(W), y: horizon)); ctx.strokePath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)

// Cut-corner frame
let inset: CGFloat = 36, cut: CGFloat = 34
let frame = CGMutablePath()
frame.move(to: CGPoint(x: inset + cut, y: CGFloat(H) - inset))
frame.addLine(to: CGPoint(x: CGFloat(W) - inset, y: CGFloat(H) - inset))
frame.addLine(to: CGPoint(x: CGFloat(W) - inset, y: inset + cut))
frame.addLine(to: CGPoint(x: CGFloat(W) - inset - cut, y: inset))
frame.addLine(to: CGPoint(x: inset, y: inset))
frame.addLine(to: CGPoint(x: inset, y: CGFloat(H) - inset - cut))
frame.closeSubpath()
ctx.setShadow(offset: .zero, blur: 14, color: cyan.withAlphaComponent(0.8).cgColor)
ctx.setStrokeColor(cyan.withAlphaComponent(0.9).cgColor); ctx.setLineWidth(2)
ctx.addPath(frame); ctx.strokePath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)

// Text
func draw(_ text: String, font: NSFont, color: NSColor, at p: CGPoint, kern: CGFloat = 0, glow: NSColor? = nil) {
    if let glow { ctx.setShadow(offset: .zero, blur: 16, color: glow.cgColor) }
    NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: kern]).draw(at: p)
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
}
let grotesk = NSFont(name: "SpaceGrotesk-Medium", size: 92) ?? .systemFont(ofSize: 92, weight: .semibold)
let inter = NSFont(name: "Inter-Regular", size: 34) ?? .systemFont(ofSize: 34)
draw("// WHAT YOUR AIs REMEMBER", font: .monospacedSystemFont(ofSize: 24, weight: .medium), color: green, at: CGPoint(x: 92, y: 468), kern: 2)
// Offset copies for a still "glitch" edge
draw("WHAT AI KNOWS", font: grotesk, color: magenta.withAlphaComponent(0.55), at: CGPoint(x: 95, y: 352), kern: 10)
draw("WHAT AI KNOWS", font: grotesk, color: cyan.withAlphaComponent(0.55), at: CGPoint(x: 89, y: 348), kern: 10)
draw("WHAT AI KNOWS", font: grotesk, color: rgb(0xF2F7FF), at: CGPoint(x: 92, y: 350), kern: 10, glow: cyan.withAlphaComponent(0.6))
draw("See what ChatGPT, Claude and Gemini say they", font: inter, color: rgb(0xD6E2F0), at: CGPoint(x: 92, y: 286))
draw("remember about you. Nothing leaves your phone.", font: inter, color: rgb(0xD6E2F0), at: CGPoint(x: 92, y: 242))
draw("whataiknows.app", font: .monospacedSystemFont(ofSize: 26, weight: .semibold), color: green, at: CGPoint(x: 92, y: 190))
draw("▌", font: .monospacedSystemFont(ofSize: 26, weight: .semibold), color: green, at: CGPoint(x: 340, y: 190))

NSGraphicsContext.restoreGraphicsState()
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: outPath))
print("Wrote \(outPath) (\(W)×\(H))")

import SwiftUI
import RMCCore

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typo.bodyMedium)
            .foregroundStyle(isEnabled ? Tok.onHeading : Tok.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            // Disabled: muted on `border` keeps 4.5:1 in both modes (on `pillBorder` it was 3.7:1 in light mode).
            .background(Capsule().fill(isEnabled ? Tok.heading.opacity(configuration.isPressed ? 0.8 : 1) : Tok.border))
            .contentShape(Capsule())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typo.bodyMedium)
            .foregroundStyle(isEnabled ? Tok.text : Tok.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .background(Capsule().fill(Tok.surface.opacity(configuration.isPressed ? 0.7 : 1)))
            .overlay(Capsule().stroke(Tok.pillBorder, lineWidth: 1))
            .contentShape(Capsule())
    }
}

struct TextLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typo.bodyMedium)
            .foregroundStyle(Tok.heading.opacity(configuration.isPressed ? 0.6 : 1))
            .underline(true, color: Tok.muted)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// A small, quiet link for the less important ways out of a screen (the first screen's footer).
struct QuietLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typo.meta)
            .foregroundStyle(Tok.muted.opacity(configuration.isPressed ? 0.6 : 1))
            .underline(true, color: Tok.border)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == QuietLinkButtonStyle { static var quietLink: QuietLinkButtonStyle { QuietLinkButtonStyle() } }
extension ButtonStyle where Self == PrimaryButtonStyle { static var primary: PrimaryButtonStyle { PrimaryButtonStyle() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() } }
extension ButtonStyle where Self == TextLinkButtonStyle { static var textLink: TextLinkButtonStyle { TextLinkButtonStyle() } }

// MARK: - Chips, pills and tags

/// A filter or choice chip: height 44, fully rounded, padding 0 12, dot 8.
struct Chip: View {
    var title: String
    var color: Color?
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let color { Circle().fill(color).frame(width: 8, height: 8) }
                Text(title).font(Typo.chip).lineLimit(1)
            }
            .foregroundStyle(selected ? Tok.onHeading : Tok.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(selected ? Tok.heading : Tok.ground))
            .overlay(Capsule().stroke(selected ? Tok.heading : Tok.pillBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

enum TagStyle { case guessed, told, neutral }

/// "Guessed", "It guessed", "You told it" tags: padding 5/8, radius 10.
struct Tag: View {
    var text: String
    var style: TagStyle
    var body: some View {
        Text(text)
            .font(Typo.tag)
            .foregroundStyle(style == .guessed ? Tok.guessText : Tok.text)
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(style == .guessed ? Tok.guessBg : Tok.divider))
            .fixedSize()
    }
}

/// A row of AI color dots.
struct AIDots: View {
    var keys: [String]
    var size: CGFloat = 8
    var hollow: Bool = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(keys, id: \.self) { key in
                if hollow {
                    Circle().fill(Tok.ground).overlay(Circle().stroke(Tok.ai(key), lineWidth: 1.6)).frame(width: size, height: size)
                } else {
                    Circle().fill(Tok.ai(key)).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Text pieces

struct Wordmark: View {
    var body: some View {
        Text("What AI Knows")
            .font(Typo.wordmark)
            .tracking(12 * 0.04)
            .foregroundStyle(Tok.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

struct H1: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Typo.h1)
            .foregroundStyle(Tok.heading)
            .lineSpacing(24 * 0.2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct H2: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Typo.h2)
            .foregroundStyle(Tok.heading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct BodyText: View {
    var text: String
    var color: Color = Tok.text
    init(_ text: String, color: Color = Tok.text) { self.text = text; self.color = color }
    var body: some View {
        Text(text)
            .font(Typo.body)
            .foregroundStyle(color)
            .lineSpacing(15 * 0.35)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct MetaText: View {
    var text: String
    var color: Color = Tok.muted
    init(_ text: String, color: Color = Tok.muted) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(Typo.meta).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Surfaces

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Tok.raised))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tok.border, lineWidth: 1))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }

    /// Standard sheet presentation: surface background, top radius 20, drag indicator, medium and large detents.
    func rmcSheet(startLarge: Bool = true) -> some View {
        modifier(SheetStyle(startLarge: startLarge))
    }
}

struct SheetStyle: ViewModifier {
    var startLarge: Bool
    @State private var detent: PresentationDetent = .large
    func body(content: Content) -> some View {
        content
            .presentationDetents([.medium, .large], selection: $detent)
            .presentationDragIndicator(.visible)
            .presentationBackground(Tok.surface)
            .presentationCornerRadius(20)
            .toggleStyle(.rmc)
            .onAppear { detent = startLarge ? .large : .medium }
    }
}

/// A sheet's title row with a close button.
struct SheetHeader: View {
    var title: String
    var close: () -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            H2(title)
            Spacer()
            Button(action: close) {
                Text("Close")
                    .font(Typo.bodyMedium)
                    .foregroundStyle(Tok.muted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A section title in muted caps-free text, with an optional symbol before it.
struct SectionLabel: View {
    var text: String
    var icon: String?
    init(_ text: String, icon: String? = nil) { self.text = text; self.icon = icon }
    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon).font(Typo.metaMedium).foregroundStyle(Tok.muted).accessibilityHidden(true)
            }
            Text(text)
                .font(Typo.metaMedium)
                .foregroundStyle(Tok.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Cards, numbers and progress

/// A symbol in a small dark circle, before a card's title.
struct IconBadge: View {
    var systemName: String
    var tint: Color = Tok.text
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Tok.ground))
            .overlay(Circle().stroke(Tok.border, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// A card with a symbol and a heading on top, then its rows.
struct CardSection<Content: View>: View {
    var title: String
    var icon: String
    var trailing: String?
    var content: Content

    init(_ title: String, icon: String, trailing: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                IconBadge(systemName: icon)
                H2(title)
                Spacer(minLength: 0)
                if let trailing { MetaText(trailing) }
            }
            // One heading for VoiceOver ("People close to you, 1"), covering the symbol too: a hidden symbol on its
            // own, such as two people or a 2×2 grid, was read by the audit as text with no element (Xcode 27.2).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trailing.map { "\(title), \($0)" } ?? title)
            .accessibilityAddTraits([.isHeader, .isStaticText])
            .padding(.bottom, 6)
            content
        }
        .card()
    }
}

/// A topic that folds: a header row with the topic's name and how many things are in it, and its rows underneath
/// only once it's tapped open (Andrew, Dec 11: "grouped so all you do is tap and the list is expanded"). Closed, a
/// page is a short list of topics with their counts. `card` draws it as its own card; without, it's a row with a line
/// under it, for a list inside a card.
struct FoldingSection<Content: View>: View {
    var title: String
    var icon: String?
    var count: Int
    var identifier: String
    var card = true
    @Binding var expanded: Bool
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let section = VStack(alignment: .leading, spacing: 0) {
            Button {
                if reduceMotion { expanded.toggle() } else { withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() } }
            } label: {
                HStack(spacing: 10) {
                    if let icon { IconBadge(systemName: icon) }
                    Text(title)
                        .font(card ? Typo.h2 : Typo.bodyMedium)
                        .foregroundStyle(Tok.heading)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text("\(count)")
                        .font(Typo.metaMedium)
                        .foregroundStyle(Tok.text)
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Tok.ground))
                        .overlay(Capsule().stroke(Tok.border, lineWidth: 1))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tok.muted)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(count)")
            .accessibilityValue(expanded ? "Open" : "Closed")
            .accessibilityHint(expanded ? "Hides what's in it" : "Shows what's in it")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
            if expanded {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .padding(.top, card ? 6 : 2)
                    .padding(.bottom, card ? 0 : 8)
            }
        }
        if card {
            section.card()
        } else {
            section.overlay(alignment: .bottom) { Rectangle().fill(Tok.divider).frame(height: 1) }
        }
    }
}

/// "Open all" / "Close all" over a list of `FoldingSection`s. The whole 44-point-high area is the button, not just
/// its words (the accessibility audit, Dec 11).
struct OpenAllButton: View {
    var allOpen: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(allOpen ? "Close all" : "Open all")
                .font(Typo.metaMedium)
                .foregroundStyle(Tok.text)
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A button title with a symbol before it. The symbol is hidden from VoiceOver, so the button reads as its title.
struct IconLabel: View {
    var title: String
    var systemImage: String
    init(_ title: String, systemImage: String) { self.title = title; self.systemImage = systemImage }
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).accessibilityHidden(true)
            Text(title)
        }
    }
}

/// One number in a stat tile.
struct Stat: Identifiable {
    var value: String
    var label: String
    var tint: Color = Tok.heading
    var id: String { label }
}

/// A headline number with a short label under it.
struct StatTile: View {
    var stat: Stat
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stat.value)
                .font(Typo.stat)
                .foregroundStyle(stat.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(stat.label)
                .font(Typo.meta)
                .foregroundStyle(Tok.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Tok.raised))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Tok.border, lineWidth: 1))
    }
}

/// Stat tiles side by side. At the accessibility text sizes three stacked tiles filled the screen, so there the
/// numbers are one line of text that wraps (`StatLine`). VoiceOver reads `summary`, one sentence, either way.
struct StatRow: View {
    var stats: [Stat]
    var summary: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            StatLine(stats: stats, summary: summary)
        } else {
            HStack(spacing: 8) {
                ForEach(stats) { StatTile(stat: $0) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary)
            .accessibilityAddTraits(.isStaticText)
        }
    }
}

/// Compact tiles: the number and its label side by side, one line high, so a row of them takes about as much room
/// as a line of text (the map's numbers, under the map). VoiceOver reads the row as `summary`.
struct CompactStatRow: View {
    var stats: [Stat]
    var summary: String

    var body: some View {
        // Tight padding so a label like "known by ChatGPT" fits on one line in half an iPhone 17 Pro's width (with 12 pt it
        // wrapped and made the whole row taller). On a narrower screen or at larger text a label wraps instead.
        HStack(spacing: 6) {
            ForEach(stats) { stat in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(stat.value).font(Typo.statInline).foregroundStyle(stat.tint)
                    Text(stat.label).font(Typo.meta).foregroundStyle(Tok.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(Tok.raised))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tok.border, lineWidth: 1))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// The numbers in one line of text, big and bright, with muted labels: "13 facts · 3 AIs". It wraps
/// like text, for the map at the accessibility text sizes. VoiceOver reads `summary`.
struct StatLine: View {
    var stats: [Stat]
    var summary: String

    var body: some View {
        line
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(summary)
    }

    private var line: Text {
        var result = Text(verbatim: "")
        for (index, stat) in stats.enumerated() {
            let separator = Text(verbatim: index == 0 ? "" : "  ·  ").font(Typo.meta).foregroundStyle(Tok.muted)
            let number = Text(verbatim: stat.value).font(Typo.statInline).foregroundStyle(stat.tint)
            let label = Text(verbatim: " " + stat.label).font(Typo.meta).foregroundStyle(Tok.muted)
            result = Text("\(result)\(separator)\(number)\(label)")
        }
        return result
    }
}

/// A thin bar for how far along something is (grading, a request's deadline). Hidden from VoiceOver: the text
/// next to it says the same.
struct ProgressBar: View {
    var fraction: Double
    var tint: Color = Tok.heading
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tok.border)
                Capsule().fill(tint).frame(width: max(6, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A dismissible banner (nudges).
struct Banner: View {
    var text: String
    var actionTitle: String?
    var action: (() -> Void)?
    var dismiss: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(text).font(Typo.meta).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(actionTitle, action: action).font(Typo.metaMedium).foregroundStyle(Tok.heading).frame(minHeight: 32)
                }
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .medium)).foregroundStyle(Tok.muted)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Tok.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tok.border, lineWidth: 1))
    }
}

/// A search box: a magnifying glass, the field, and a clear button while there's text.
struct SearchField: View {
    var prompt: String
    @Binding var text: String
    var identifier: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Tok.muted).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Tok.muted))
                .font(Typo.body)
                .foregroundStyle(Tok.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier(identifier)
            if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.muted).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 12).fill(Tok.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tok.pillBorder))
    }
}

/// A row that toggles a checkmark.
struct CheckRow: View {
    var title: String
    var subtitle: String?
    var checked: Bool
    var toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(checked ? Tok.heading : Tok.muted)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.row).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle { MetaText(subtitle) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

/// A plain navigation-style row.
struct NavRow: View {
    var title: String
    var subtitle: String?
    var trailing: String?
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.row).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                if let subtitle { MetaText(subtitle) }
            }
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(Typo.meta).foregroundStyle(Tok.muted).multilineTextAlignment(.trailing) }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .medium)).foregroundStyle(Tok.muted)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Tok.border).frame(height: 1) }
}

/// The plain ground-colored cover shown in the app switcher.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Tok.ground.ignoresSafeArea()
            Wordmark()
        }
    }
}

/// A switch in the app's palette: heading track with a ground thumb when on, pill-border track when off.
struct RMCToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .center, spacing: 12) {
                configuration.label
                    .font(Typo.body)
                    .foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Capsule()
                    .fill(configuration.isOn ? Tok.heading : Tok.pillBorder)
                    .frame(width: 51, height: 31)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn ? Tok.ground : Tok.muted).padding(3)
                    }
                    .animation(.easeOut(duration: 0.15), value: configuration.isOn)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

extension ToggleStyle where Self == RMCToggleStyle { static var rmc: RMCToggleStyle { RMCToggleStyle() } }

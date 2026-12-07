import SwiftUI
import UIKit
import RMCCore

// Share cards (section 9.5): 360×450 pt, rendered at scale 3 to 1080×1350 px.
// Sizes below are written in card pixels and divided by 3. No logos, ever.

/// The static net behind every share card.
struct CardNet: View {
    var body: some View {
        Canvas { context, size in
            let scale = size.height / MapGeometry.height
            context.translateBy(x: (size.width - MapGeometry.width * scale) / 2, y: 0)
            context.scaleBy(x: scale, y: scale)
            for i in 0..<10 {
                context.stroke(HeroDrawing.path(MapGeometry.netAcross(i, density: 3)), with: .color(Tok.net.opacity(0.16)), lineWidth: 1 / scale)
            }
            for j in 0..<11 {
                context.stroke(HeroDrawing.path(MapGeometry.netDown(j, density: 3)), with: .color(Tok.net.opacity(0.11)), lineWidth: 1 / scale)
            }
        }
        .background(Tok.ground)
    }
}

/// Common frame: ground, net, 64 px margin, footer.
struct CardFrame<Content: View>: View {
    var footer: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            CardNet()
            VStack(alignment: .leading, spacing: 0) {
                // Cards are top-aligned unless they add their own spacers (CardBody centers its block).
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Text(footer)
                    .font(Typo.cardInter(28))
                    .foregroundStyle(Tok.muted)
            }
            .padding(64.0 / 3)
        }
        .frame(width: 360, height: 450)
        .environment(\.dynamicTypeSize, .large)
    }
}

struct CardTitle: View {
    var text: String
    var body: some View {
        Text(text)
            .font(Typo.cardGrotesk(64))
            .foregroundStyle(Tok.heading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The part of a card under its title, centered between the title and the footer so a short card
/// doesn't leave its bottom half empty. Sizes stay as 9.5 sets them. Its spacers join CardFrame's stack.
struct CardBody<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Spacer(minLength: 40.0 / 3)
        VStack(alignment: .leading, spacing: 0) { content }
        Spacer(minLength: 40.0 / 3)
    }
}

struct CardLabel: View {
    var text: String
    var body: some View {
        Text(text).font(Typo.cardInter(32)).foregroundStyle(Tok.muted)
    }
}

/// "ChatGPT thinks it knows 47 things about me." Numbers only, unless the person adds one wrong guess.
struct ResultsCardView: View {
    var data: ResultsCardData

    var body: some View {
        CardFrame(footer: ResultsCardData.footer) {
            if data.count == 0 {
                CardTitle(text: data.headline)
            } else {
                Text(data.lead).font(Typo.cardInter(40)).foregroundStyle(Tok.muted)
                Text("\(data.count)")
                    .font(Typo.cardGrotesk(240))
                    .foregroundStyle(Tok.heading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(data.tail).font(Typo.cardGrotesk(60)).foregroundStyle(Tok.heading)
                VStack(alignment: .leading, spacing: 12.0 / 3) {
                    ForEach(data.lines, id: \.self) { line in
                        Text(line).font(Typo.cardInter(42, medium: true)).foregroundStyle(Tok.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 36.0 / 3)
                if !data.rows.isEmpty {
                    FlowLayout(spacing: 24.0 / 3) {
                        ForEach(data.rows) { row in
                            HStack(spacing: 10.0 / 3) {
                                Circle().fill(Tok.ai(row.aiKey)).frame(width: 24.0 / 3, height: 24.0 / 3)
                                Text("\(row.label) \(row.knows)").font(Typo.cardInter(30)).foregroundStyle(Tok.muted)
                            }
                        }
                    }
                    .padding(.top, 28.0 / 3)
                }
                if let guess = data.wrongGuess {
                    VStack(alignment: .leading, spacing: 8.0 / 3) {
                        CardLabel(text: guess.heading)
                        Text(guess.quoted)
                            .font(Typo.cardInter(40))
                            .foregroundStyle(Tok.text)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 32.0 / 3)
                }
                Spacer(minLength: 24.0 / 3)
                Text(ResultsCardData.question)
                    .font(Typo.cardGrotesk(56))
                    .foregroundStyle(Tok.heading)
                    .padding(.bottom, 16.0 / 3)
            }
        }
    }
}

/// One AI's three layers (section 8.12).
struct ServiceCardView: View {
    var info: ServiceInfo
    var date: Date

    var body: some View {
        CardFrame(footer: ResultsCardData.footer) {
            CardTitle(text: "\(info.label) by \(info.company)")
                .padding(.bottom, 32.0 / 3)
            VStack(alignment: .leading, spacing: 24.0 / 3) {
                layer("Its memory", info.memory)
                layer("Its copy of your chats", info.theirCopy)
                layer("Trained models", info.models)
            }
            CardLabel(text: "Facts as of \(DateText.long(date))")
                .padding(.top, 24.0 / 3)
        }
    }

    private func layer(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4.0 / 3) {
            Text(title).font(Typo.cardInter(32, medium: true)).foregroundStyle(Tok.heading)
            Text(text).font(Typo.cardInter(28)).foregroundStyle(Tok.text).lineLimit(5).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "My transparency report" (section 8.16). Never fact text.
struct TransparencyCardView: View {
    var data: TransparencyReportData
    var excluded: Set<String>

    var body: some View {
        CardFrame(footer: TransparencyReportData.footer) {
            CardTitle(text: "My AI transparency report")
            CardBody {
                Text(data.headline).font(Typo.cardInter(40, medium: true)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 8.0 / 3) {
                    CardLabel(text: "Asked to forget")
                    Text(data.forgetLine).font(Typo.cardInter(36)).foregroundStyle(Tok.text)
                }
                .padding(.top, 32.0 / 3)
                let lines = data.companyLines.filter { !excluded.contains($0.id) }
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 8.0 / 3) {
                        CardLabel(text: "Privacy requests")
                        ForEach(lines.prefix(5)) { line in
                            Text(line.line).font(Typo.cardInter(36)).foregroundStyle(Tok.text)
                        }
                    }
                    .padding(.top, 32.0 / 3)
                }
            }
        }
    }
}

/// A receipt for one privacy request (section 8.14). No facts, ever.
struct ReceiptCardView: View {
    var receipt: RequestReceipt

    var body: some View {
        CardFrame(footer: ResultsCardData.footer) {
            CardTitle(text: receipt.headline)
            CardBody {
                Text(receipt.outcome).font(Typo.cardInter(44, medium: true)).foregroundStyle(Tok.text)
            }
        }
    }
}

/// A card preview at a reduced size plus a ShareLink with the rendered PNG.
struct CardPreview<Card: View>: View {
    var scale: CGFloat = 0.8
    var card: Card
    /// With a label, the preview is the rendered picture that gets shared, read by VoiceOver as one image with
    /// this label. A scaled-down live view showed text that can't follow Dynamic Type and that the accessibility
    /// audit reported as clipped (overnight audit, Phase 7).
    var label: String? = nil

    var body: some View {
        if let label, let image = CardRenderer.image(card) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 360 * scale, height: 450 * scale)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Tok.border, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(label)
                .frame(maxWidth: .infinity)
        } else {
            card
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: 360 * scale, height: 450 * scale, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Tok.border, lineWidth: 1))
                .frame(maxWidth: .infinity)
        }
    }
}

/// A shareable PNG made from a card view.
struct CardImage: Transferable, Sendable {
    var png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in item.png }
    }
}

struct ShareCardButton<Card: View>: View {
    var title: String
    var subject: String
    /// The caption sent with the image, for apps that show one.
    var message: String? = nil
    var card: Card

    var body: some View {
        if let image = CardRenderer.image(card), let png = image.pngData() {
            ShareLink(item: CardImage(png: png), subject: Text(subject), message: message.map { Text($0) },
                      preview: SharePreview(subject, image: Image(uiImage: image))) {
                Text(title).frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("shareCard")
        }
    }
}

/// Share my results: the card, one Share button, and an optional wrong guess (off unless turned on).
struct ResultsCardSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var wrongGuessId: String?
    @State private var showWrongGuess = false

    var body: some View {
        let data = ResultsCardData.make(from: model.vault, wrongGuessId: wrongGuessId, showWrongGuess: showWrongGuess)
        let wrong = model.vault.wrongGuesses().filter { model.vault.guessingAI(of: $0) != nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "Share my results") { dismiss() }
                CardPreview(scale: 0.8, card: ResultsCardView(data: data),
                            label: ([data.headline] + data.lines + [ResultsCardData.question]).joined(separator: " "))
                ShareCardButton(title: "Share", subject: ResultsCardData.title, message: data.shareMessage,
                                card: ResultsCardView(data: data))
                MetaText(data.wrongGuess == nil
                         ? "Only these numbers are shared. Nothing your AIs know about you is on the card."
                         : "The card shows one wrong guess. Everything else is numbers.")
                if !wrong.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Add a funny wrong guess", isOn: $showWrongGuess.animation())
                            .font(Typo.bodyMedium)
                            .foregroundStyle(Tok.text)
                            .accessibilityIdentifier("showWrongGuess")
                        MetaText("This puts one thing you marked wrong on the card. Pick one you're happy for anyone to see.")
                        if showWrongGuess {
                            ForEach(wrong.prefix(6)) { fact in
                                CheckRow(title: fact.text, subtitle: model.vault.guessingAI(of: fact).map { model.vault.label(for: $0) },
                                         checked: data.wrongGuess?.factId == fact.id) {
                                    wrongGuessId = fact.id
                                }
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(20)
        }
    }
}

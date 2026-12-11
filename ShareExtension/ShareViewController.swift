import UIKit
import UniformTypeIdentifiers

/// The share extension (phase 2, S1): in any AI app, share a reply to What AI Knows. It saves the text in the
/// App Group container and says "Open What AI Knows to review". Nothing is imported until the person reviews it
/// in the app. No network code, and the text never leaves the device.
final class ShareViewController: UIViewController {
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let doneButton = UIButton(type: .system)

    /// The app's colors (Tokens.swift), one for each mode.
    private static func color(dark: UInt32, light: UInt32) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .light ? light : dark
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Follows the iPhone's light or dark setting (light mode, Dec 11). The app's own choice in Settings lives
        // in its encrypted file, which the extension can't read.
        view.backgroundColor = Self.color(dark: 0x141A23, light: 0xFAFBFC)

        titleLabel.font = .preferredFont(forTextStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = Self.color(dark: 0xF2F5F9, light: 0x0D1117)
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        titleLabel.text = "Saving…"

        bodyLabel.font = .preferredFont(forTextStyle: .body)
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.textColor = Self.color(dark: 0xE8EDF4, light: 0x1A212C)
        bodyLabel.numberOfLines = 0

        var config = UIButton.Configuration.filled()
        config.title = "Done"
        config.baseBackgroundColor = Self.color(dark: 0xF2F5F9, light: 0x0D1117)
        config.baseForegroundColor = Self.color(dark: 0x0D1117, light: 0xFFFFFF)
        config.cornerStyle = .capsule
        doneButton.configuration = config
        doneButton.addAction(UIAction { [weak self] _ in self?.finish() }, for: .primaryActionTriggered)

        let stack = UIStackView(arrangedSubviews: [titleLabel, bodyLabel, doneButton])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 32),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50),
        ])

        loadSharedText { [weak self] text in self?.save(text) }
    }

    /// The first plain-text attachment of the shared items. A link with no text comes back as `linkOnly`.
    private func loadSharedText(_ done: @escaping @MainActor @Sendable (String?) -> Void) {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let attachments = providers.map {
            PendingShareStore.Attachment(isText: $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                                         isLink: $0.hasItemConformingToTypeIdentifier(UTType.url.identifier))
        }
        let contentText = items.compactMap { $0.attributedContentText?.string }.first { !$0.isEmpty }
        let provider: NSItemProvider
        switch PendingShareStore.source(of: attachments, contentText: contentText) {
        case .attachment(let index): provider = providers[index]
        case .contentText(let text): done(text); return
        case .linkOnly: done(Self.linkOnly); return
        case .nothing: done(nil); return
        }
        // loadItem, not loadObject(NSString): Safari's selected text can't be coerced to NSString.
        provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
            let text = PendingShareStore.text(fromItem: item) ?? contentText
            Task { @MainActor in done(text) }
        }
    }

    /// Stands for "only a link was shared"; never saved.
    private static let linkOnly = "\u{0}link"

    private func save(_ text: String?) {
        if let text, text == Self.linkOnly || PendingShareStore.isOnlyALink(text) {
            show(PendingShareStore.linkTitle, PendingShareStore.linkMessage)
            return
        }
        guard let text, let store = PendingShareStore.appGroup() else {
            show("Nothing to save", "What AI Knows couldn't read text from what you shared. Copy the reply and paste it in What AI Knows instead.")
            return
        }
        do {
            try store.save(text)
            show("Saved", "Open What AI Knows to review")
        } catch PendingShareStore.SaveError.tooLong {
            show("Too long to share", "Copy the reply and paste it in What AI Knows instead.")
        } catch {
            show("Nothing to save", "What AI Knows couldn't save what you shared. Copy the reply and paste it in What AI Knows instead.")
        }
    }

    private func show(_ title: String, _ body: String) {
        titleLabel.text = title
        bodyLabel.text = body
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}

import SwiftUI
import RMCCore
import UniformTypeIdentifiers
@preconcurrency import UserNotifications

/// Copying to the clipboard. Anything holding facts stays on this device and expires after 5 minutes.
enum Clipboard {
    @MainActor
    static func copy(_ text: String, sensitive: Bool) {
        if sensitive {
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]],
                                          options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
        } else {
            UIPasteboard.general.string = text
        }
    }
}

/// Opens an AI's app (Andrew, Dec 11: "Open ChatGPT" went to the website though the app was installed). Tries each
/// of `links.app` in turn: a universal link only if an installed app claims it, a scheme only if an app answers to it.
/// Stop at the first successful handoff. The website fallback lets iOS handle the HTTPS link normally.
@MainActor
enum AppOpener {
    private static var opening = false

    /// Returns true if an app opened (false: the website opened, or nothing did).
    @discardableResult
    static func open(_ links: AppLinks) async -> Bool {
        // A rapid second tap during UIKit's first handoff should not trigger another fallback.
        guard !opening else { return false }
        opening = true
        defer { opening = false }
        for link in links.app {
            switch link {
            case .universal(let url):
                if await UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { return true }
            case .scheme(let url):
                if await UIApplication.shared.open(url) { return true }
            }
        }
        if let web = links.web { _ = await UIApplication.shared.open(web) }
        return false
    }
}

/// Local reminders. Permission is asked only the first time the person asks to be reminded.
/// Reminder text never includes facts, because it can show on the lock screen.
enum Reminders {
    /// Schedules a reminder at a date; returns false if permission was refused or it couldn't be added.
    static func schedule(id: String, title: String, body: String, at date: Date) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    /// "Send a test reminder in 10 seconds" (Troubleshooting). Asks for permission if needed: the person asked.
    static func scheduleTest() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        let content = UNMutableNotificationContent()
        content.title = "What AI Knows test reminder"
        content.body = "Reminders work on this iPhone."
        let request = UNNotificationRequest(identifier: "test-reminder", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false))
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    /// 9:00 on the given day.
    static func nineAM(on date: Date) -> Date {
        Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    /// The reminder for a request's due date. Both places that set it use this, so the wording stays the same.
    static func scheduleDue(requestId: String, company: String, due: Date) async -> Bool {
        await schedule(id: "due-\(requestId)", title: "\(company)'s answer is due",
                       body: "Your privacy request to \(company) is due today.", at: nineAM(on: due))
    }

    /// When the due date moves, a reminder the person set moves with it (Codex audit, Dec 11). One that already went
    /// off is set again for the new date; with none, nothing is asked or added.
    static func moveDue(requestId: String, company: String, due: Date) async {
        let id = "due-\(requestId)"
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        guard pending.contains(id) || delivered.contains(id) else { return }
        _ = await scheduleDue(requestId: requestId, company: company, due: due)
    }

    static func cancel(ids: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}

/// Shows reminders as banners while What AI Knows is open, too (otherwise iOS hides them in the foreground).
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

/// Renders share cards to PNG-ready images.
enum CardRenderer {
    /// Renders a 360×450 pt view at scale 3 (1080×1350 px).
    @MainActor
    static func image<V: View>(_ view: V) -> UIImage? {
        let renderer = ImageRenderer(content: view.frame(width: 360, height: 450).environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage
    }
}

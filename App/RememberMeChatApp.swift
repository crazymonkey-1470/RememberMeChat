import SwiftUI
@preconcurrency import UserNotifications

@main
struct RememberMeChatApp: App {
    @State private var model: AppModel

    init() {
        RootView.configureTabBar()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.colorScheme)
        }
    }
}

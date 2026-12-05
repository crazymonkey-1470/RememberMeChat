import SwiftUI

@main
struct RememberMeChatApp: App {
    @State private var model: AppModel

    init() {
        RootView.configureTabBar()
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

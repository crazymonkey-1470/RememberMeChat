import SwiftUI

@main
struct RememberMeChatApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0x0D / 255, green: 0x11 / 255, blue: 0x17 / 255).ignoresSafeArea()
                Text("RememberMeChat")
                    .font(.custom("SpaceGroteskLight-Medium", size: 12, relativeTo: .caption))
                    .foregroundStyle(Color(red: 0x9A / 255, green: 0xA4 / 255, blue: 0xB2 / 255))
                    .accessibilityIdentifier("wordmark")
            }
            .preferredColorScheme(.dark)
        }
    }
}

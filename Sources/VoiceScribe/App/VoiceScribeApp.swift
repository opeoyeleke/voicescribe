import SwiftUI
import KeyboardShortcuts

@main
struct VoiceScribeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Menu bar + overlay app — Settings window is managed by AppDelegate.
        // SwiftUI App requires at least one Scene; this empty Settings is unused.
        Settings { EmptyView() }
    }
}

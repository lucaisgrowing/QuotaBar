import AppKit
import SwiftUI
import QuotaBarCore

@main
struct QuotaBarApp: App {
    @NSApplicationDelegateAdaptor(QuotaBarAppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class QuotaBarAppDelegate: NSObject, NSApplicationDelegate {
    private let appState = AppState()
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusBarController = StatusBarController(appState: appState)
    }
}

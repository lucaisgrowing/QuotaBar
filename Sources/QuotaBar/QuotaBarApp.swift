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
        let controller = StatusBarController(appState: appState)
        statusBarController = controller
        // Briefly show popover on manual launch so the user immediately sees where the menu bar icon lives
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            controller.openPopover()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.openPopover()
        return true
    }
}

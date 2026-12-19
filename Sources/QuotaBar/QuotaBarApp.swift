import AppKit
import Foundation
import QuotaBarCore

/// Pure AppKit entry point (no SwiftUI `Settings` scene) so macOS never spawns
/// an unwanted empty "QuotaBar Settings" window.
@main
@MainActor
enum QuotaBarEntry {
    private static let delegate = QuotaBarAppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class QuotaBarAppDelegate: NSObject, NSApplicationDelegate {
    private let appState = AppState()
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = StatusBarController(appState: appState)
        statusBarController = controller
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            controller.openPopover()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.openPopover()
        return true
    }
}

import SwiftUI
import QuotaBarCore

@main
struct QuotaBarApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(appState: appState)
        } label: {
            MenuBarLabelView(appState: appState)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabelView: View {
    let appState: AppState

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: appState.menuBarIconImage)
            if let badge = appState.menuBarBadgeText(at: appState.clockTick) {
                Text(badge)
                    .monospacedDigit()
            }
        }
    }
}

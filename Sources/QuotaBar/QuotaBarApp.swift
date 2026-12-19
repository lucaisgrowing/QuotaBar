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
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 4) {
                Image(systemName: appState.menuBarIconName)
                if let badge = appState.menuBarBadgeText(at: context.date) {
                    Text(badge)
                        .monospacedDigit()
                }
            }
        }
    }
}

import AppKit
import SwiftUI
import Observation
import QuotaBarCore

/// Native AppKit `NSStatusItem` + `NSPopover` controller so left-click opens the
/// Liquid Glass popover and right-click opens a standard macOS context menu (with Quit ⌘Q).
@MainActor
final class StatusBarController: NSObject {
    private let appState: AppState
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var contextMenu: NSMenu

    init(appState: AppState) {
        self.appState = appState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.contextMenu = NSMenu()
        super.init()

        configurePopover()
        configureContextMenu()
        configureStatusButton()
        statusItem.isVisible = true
        statusItem.autosaveName = "QuotaBarStatusItem"
        observeState()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        let hosting = NSHostingController(rootView: MenuBarPopoverView(appState: appState))
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        popover.contentViewController = hosting
    }

    private func configureContextMenu() {
        let openItem = NSMenuItem(title: "打开 QuotaBar", action: #selector(openPopover), keyEquivalent: "")
        openItem.target = self
        contextMenu.addItem(openItem)

        let refreshItem = NSMenuItem(title: "立即刷新全部", action: #selector(refreshAll), keyEquivalent: "r")
        refreshItem.target = self
        contextMenu.addItem(refreshItem)

        contextMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 QuotaBar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        contextMenu.addItem(quitItem)
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusButton()
    }

    private func updateStatusButton() {
        guard let button = statusItem.button else { return }
        button.image = appState.menuBarIconImage
        if let badge = appState.menuBarBadgeText(at: appState.clockTick) {
            button.title = " \(badge)"
        } else {
            button.title = ""
        }
    }

    private func observeState() {
        withObservationTracking {
            _ = appState.menuBarIconImage
            _ = appState.clockTick
            _ = appState.accounts
            _ = appState.isRefreshing
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusButton()
                self.observeState()
            }
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }

        if event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            if popover.isShown {
                popover.performClose(nil)
            }
            statusItem.menu = contextMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            togglePopover()
        }
    }

    @objc func openPopover() {
        statusItem.isVisible = true
        if !popover.isShown, let button = statusItem.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            openPopover()
        }
    }

    @objc private func refreshAll() {
        Task { await appState.refreshAll() }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

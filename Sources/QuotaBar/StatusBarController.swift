import AppKit
import SwiftUI
import Observation
import QuotaBarCore

/// Borderless floating `NSPanel` (inspired by `tokens-menubar`'s LiquidGlassPanel)
/// so there are zero gray NSPopover margins, zero awkward arrows, and clean top-right
/// fallback positioning even if the status item is behind a MacBook notch.
private final class FloatingQuotaPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class StatusBarController: NSObject {
    private let appState: AppState
    private let statusItem: NSStatusItem
    private let panel: FloatingQuotaPanel
    private let hostingController: NSHostingController<MenuBarPopoverView>
    private var contextMenu: NSMenu
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    init(appState: AppState) {
        self.appState = appState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.hostingController = NSHostingController(rootView: MenuBarPopoverView(appState: appState))
        self.panel = FloatingQuotaPanel(
            contentRect: NSRect(x: 0, y: 0, width: 392, height: 320),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.contextMenu = NSMenu()
        super.init()

        configurePanel()
        configureContextMenu()
        configureStatusButton()
        observeState()
    }

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false

        hostingController.sizingOptions = [.preferredContentSize]
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentViewController = hostingController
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
            _ = appState.showMenuBarText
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
            togglePanel()
            return
        }

        if event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            closePanel()
            statusItem.menu = contextMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            togglePanel()
        }
    }

    @objc func openPopover() {
        statusItem.isVisible = true
        positionPanelUnderMenuBar()
        panel.orderFrontRegardless()
        panel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installDismissMonitors()
    }

    func closePanel() {
        guard panel.isVisible else { return }
        // Don't dismiss while a SwiftUI sheet (Add Account / Timer / Paste) is attached to the panel
        if panel.attachedSheet != nil { return }
        panel.orderOut(nil)
        removeDismissMonitors()
    }

    private func togglePanel() {
        if panel.isVisible {
            closePanel()
        } else {
            openPopover()
        }
    }

    private func positionPanelUnderMenuBar() {
        hostingController.view.layoutSubtreeIfNeeded()
        let fitting = hostingController.view.fittingSize
        let width: CGFloat = 392
        let height = max(160, min(620, fitting.height))

        let screen = statusItem.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 10

        // Default fallback: cleanly pinned at top-right right below the menu bar (never bottom-left!)
        var originX = visible.maxX - width - margin
        let originY = visible.maxY - height - 8

        // Center cleanly below the status item button whenever it has a valid on-screen menu-bar frame
        // (supports both right-half icons and left-expanded icons via Ice/Bartender `>>`).
        if let button = statusItem.button,
           let btnWindow = button.window {
            let btnFrame = btnWindow.frame
            let isValidMenuBarFrame = btnFrame.width > 0
                && btnFrame.origin.y >= visible.maxY - 45
                && btnFrame.midX > visible.minX
                && btnFrame.midX < visible.maxX

            if isValidMenuBarFrame {
                originX = btnFrame.midX - width / 2
            }
        }

        // Clamp horizontally within visible screen bounds
        originX = max(visible.minX + margin, min(originX, visible.maxX - width - margin))

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.panel.attachedSheet == nil {
                    self.closePanel()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                Task { @MainActor [weak self] in
                    self?.closePanel()
                }
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let m = globalClickMonitor {
            NSEvent.removeMonitor(m)
            globalClickMonitor = nil
        }
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
    }

    @objc private func refreshAll() {
        Task { await appState.refreshAll() }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

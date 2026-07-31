import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var searchPanel: NSPanel?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    private let hotKeyManager = HotKeyManager()
    private let searchViewModel = SearchViewModel()
    private let settings = AppSettings.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // menu bar only, no Dock icon (backs up Info.plist LSUIElement)

        setupStatusItem()
        registerHotKey()

        NotificationCenter.default.addObserver(
            self, selector: #selector(hotKeyChanged), name: .findItHotKeyChanged, object: nil
        )

        if !settings.hasCompletedOnboarding {
            showOnboarding()
        }
    }

    // MARK: - Status item / menu bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "magnifyingglass.circle.fill", accessibilityDescription: "FindIt")
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { toggleSearchPanel(); return }
        if event.type == .rightMouseUp {
            showStatusMenu()
        } else {
            toggleSearchPanel()
        }
    }

    private func showStatusMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Search…", action: #selector(openSearchFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit FindIt", action: #selector(quit), keyEquivalent: "q")
        for item in menu.items { item.target = self }
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func openSearchFromMenu() { showSearchPanel() }
    @objc private func openSettingsFromMenu() { showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func hotKeyChanged() { registerHotKey() }

    private func registerHotKey() {
        hotKeyManager.register(keyCode: settings.hotKeyCode, modifiers: settings.hotKeyModifiers) { [weak self] in
            self?.toggleSearchPanel()
        }
    }

    // MARK: - Search panel

    private func toggleSearchPanel() {
        if let panel = searchPanel, panel.isVisible {
            panel.orderOut(nil)
        } else {
            showSearchPanel()
        }
    }

    private func showSearchPanel() {
        if searchPanel == nil {
            searchPanel = makeSearchPanel()
        }
        positionPanelNearMouse(searchPanel!)
        NSApp.activate(ignoringOtherApps: true)
        searchPanel?.makeKeyAndOrderFront(nil)
    }

    private func makeSearchPanel() -> NSPanel {
        let contentView = SearchView(
            viewModel: searchViewModel,
            settings: settings,
            onOpenSettings: { [weak self] in self?.showSettings() },
            onDismiss: { [weak self] in self?.searchPanel?.orderOut(nil) }
        )
        let hosting = NSHostingView(rootView: contentView)
        hosting.frame = NSRect(x: 0, y: 0, width: 640, height: 80)

        let panel = NSPanel(
            contentRect: hosting.frame,
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        return panel
    }

    private func positionPanelNearMouse(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let width: CGFloat = 640
        let x = screenFrame.midX - width / 2
        let y = screenFrame.maxY - screenFrame.height * 0.3
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: y))
    }

    // MARK: - Settings window

    private func showSettings() {
        if settingsWindow == nil {
            let contentView = SettingsView(settings: settings)
            let hosting = NSHostingController(rootView: contentView)
            let window = NSWindow(contentViewController: hosting)
            window.title = "FindIt Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Onboarding window

    private func showOnboarding() {
        let contentView = OnboardingView { [weak self] in
            self?.onboardingWindow?.close()
            self?.onboardingWindow = nil
        }
        let hosting = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Welcome to FindIt"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        onboardingWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }
}

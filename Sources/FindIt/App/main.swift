import AppKit

// Manual entry point (not @main SwiftUI App) so we fully control activation policy,
// the menu bar status item, and a borderless floating search panel — none of which
// map cleanly onto SwiftUI's WindowGroup/MenuBarExtra lifecycle for macOS 13.

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}

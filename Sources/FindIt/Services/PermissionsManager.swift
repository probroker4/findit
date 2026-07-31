import Foundation
import AppKit

/// Checks and requests Full Disk Access, needed for Spotlight metadata queries across all folders.
enum PermissionsManager {
    /// There's no public API to directly query Full Disk Access. We use a well-known
    /// protected path (TCC.db under Library/Application Support/com.apple.TCC) as a probe:
    /// reading it succeeds only with Full Disk Access granted.
    static func hasFullDiskAccess() -> Bool {
        let protectedPath = ("~/Library/Application Support/com.apple.TCC/TCC.db" as NSString).expandingTildeInPath
        return FileManager.default.isReadableFile(atPath: protectedPath)
    }

    static func openFullDiskAccessSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Deep-links to the Apple Intelligence & Siri settings pane. Falls back to opening
    /// System Settings' root if the specific pane identifier isn't recognized.
    static func openAppleIntelligenceSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension") {
            NSWorkspace.shared.open(url)
            return
        }
        if let fallback = URL(string: "x-apple.systempreferences:") {
            NSWorkspace.shared.open(fallback)
        }
    }
}

import Foundation
import AppKit

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var isRecordingHotKey: Bool = false

    let settings: AppSettings

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    func addScopeFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            var folders = settings.customFolders
            if !folders.contains(url.path) {
                folders.append(url.path)
                settings.customFolders = folders
            }
        }
    }

    func removeScopeFolder(_ path: String) {
        settings.customFolders.removeAll { $0 == path }
    }

    func recordHotKey(keyCode: UInt32, modifiers: UInt32) {
        settings.hotKeyCode = keyCode
        settings.hotKeyModifiers = modifiers
        isRecordingHotKey = false
        NotificationCenter.default.post(name: .findItHotKeyChanged, object: nil)
    }
}

extension Notification.Name {
    static let findItHotKeyChanged = Notification.Name("findItHotKeyChanged")
}

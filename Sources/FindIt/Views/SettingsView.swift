import SwiftUI
import AppKit

struct SettingsView: View {
    @StateObject var viewModel = SettingsViewModel()
    @ObservedObject var settings: AppSettings

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }
            searchTab
                .tabItem { Label("Search Scope", systemImage: "folder") }
            hotkeyTab
                .tabItem { Label("Hotkey", systemImage: "keyboard") }
        }
        .padding(20)
        .frame(width: 480, height: 380)
    }

    private var generalTab: some View {
        Form {
            appleIntelligenceStatus

            Divider().padding(.vertical, 8)

            Toggle("Local-only mode (skip AI, plain keyword search)", isOn: Binding(
                get: { settings.localOnlyMode },
                set: { settings.localOnlyMode = $0 }
            ))
            Toggle("Allow content-aware search (search inside files)", isOn: Binding(
                get: { settings.contentIndexingEnabled },
                set: { settings.contentIndexingEnabled = $0 }
            ))
            Text("Everything runs on this Mac using Apple Intelligence — nothing ever leaves your device, whether AI parsing is on or local-only mode is enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    private var appleIntelligenceStatus: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(
                OnDeviceAIStatus.shortStatusText,
                systemImage: OnDeviceAIStatus.isAvailable ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
            )
            .foregroundStyle(OnDeviceAIStatus.isAvailable ? .green : .orange)

            if !OnDeviceAIStatus.isAvailable {
                Button("Open Apple Intelligence Settings…") {
                    PermissionsManager.openAppleIntelligenceSettings()
                }
            }
        }
    }

    private var searchTab: some View {
        Form {
            Picker("Scope", selection: Binding(
                get: { settings.searchScope },
                set: { settings.searchScope = $0 }
            )) {
                ForEach(SearchScope.allCases) { scope in
                    Text(scope.displayName).tag(scope)
                }
            }

            if settings.searchScope == .customFolders {
                List {
                    ForEach(settings.customFolders, id: \.self) { path in
                        HStack {
                            Text(path).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button {
                                viewModel.removeScopeFolder(path)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(minHeight: 120)

                Button("Add Folder…") { viewModel.addScopeFolder() }
            }
        }
        .padding()
    }

    private var hotkeyTab: some View {
        Form {
            HStack {
                Text("Global hotkey")
                Spacer()
                HotKeyRecorderView(settings: settings)
            }
            Text("Click the field and press a key combination to change the shortcut used to open FindIt from anywhere.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider().padding(.vertical, 8)

            Button("Open Full Disk Access Settings…") {
                PermissionsManager.openFullDiskAccessSettings()
            }
            Text("Full Disk Access lets FindIt search Spotlight metadata across your entire disk, not just the folders Finder shows by default.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

private struct HotKeyRecorderView: View {
    @ObservedObject var settings: AppSettings
    @State private var isRecording = false

    var body: some View {
        Button {
            isRecording = true
        } label: {
            Text(isRecording ? "Press keys…" : HotKeyFormatter.displayString(keyCode: settings.hotKeyCode, modifiers: settings.hotKeyModifiers))
                .frame(width: 140)
        }
        .background(HotKeyCaptureView(isRecording: $isRecording) { keyCode, modifiers in
            settings.hotKeyCode = keyCode
            settings.hotKeyModifiers = modifiers
            NotificationCenter.default.post(name: .findItHotKeyChanged, object: nil)
        })
    }
}

/// Invisible NSViewRepresentable that becomes first responder while recording to capture the next keyDown.
private struct HotKeyCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onCapture: (UInt32, UInt32) -> Void

    func makeNSView(context: Context) -> CaptureView {
        let view = CaptureView()
        view.onCapture = { keyCode, modifiers in
            onCapture(keyCode, modifiers)
            isRecording = false
        }
        return view
    }

    func updateNSView(_ nsView: CaptureView, context: Context) {
        if isRecording {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class CaptureView: NSView {
        var onCapture: ((UInt32, UInt32) -> Void)?
        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            let modifiers = HotKeyFormatter.carbonModifiers(from: event.modifierFlags)
            onCapture?(UInt32(event.keyCode), modifiers)
        }
    }
}

import SwiftUI

struct OnboardingView: View {
    @StateObject var viewModel = OnboardingViewModel()
    var onFinished: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "magnifyingglass.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text("Welcome to FindIt")
                .font(.title2.bold())

            Text("FindIt turns plain-English descriptions into real file searches using Apple Intelligence, entirely on this Mac — nothing is ever sent anywhere. To search your whole disk, not just what Finder indexes by default, it also needs Full Disk Access.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)

            VStack(alignment: .leading, spacing: 10) {
                statusRow(
                    granted: viewModel.hasFullDiskAccess,
                    grantedText: "Full Disk Access granted",
                    notGrantedText: "Full Disk Access not yet granted",
                    action: { viewModel.openSystemSettings() }
                )
                statusRow(
                    granted: viewModel.isAppleIntelligenceAvailable,
                    grantedText: "Apple Intelligence available",
                    notGrantedText: "Apple Intelligence not yet enabled",
                    action: { viewModel.openAppleIntelligenceSettings() }
                )
            }

            Button("Continue") {
                viewModel.finishOnboarding()
                onFinished()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            Text("The hotkey and search scope can be configured any time from Settings (⚙️ in the search bar).")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
        }
        .padding(32)
        .frame(width: 480)
        .onAppear { viewModel.refreshPermissionStatus() }
        .onChange(of: viewModel.hasFullDiskAccess) { _, granted in
            if granted && viewModel.isAppleIntelligenceAvailable {
                viewModel.finishOnboarding()
                onFinished()
            }
        }
        .task {
            while !viewModel.hasFullDiskAccess {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                viewModel.refreshPermissionStatus()
            }
        }
    }

    private func statusRow(granted: Bool, grantedText: String, notGrantedText: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
            Text(granted ? grantedText : notGrantedText)
            Spacer()
            if !granted {
                Button("Open Settings…", action: action)
                    .buttonStyle(.link)
            }
        }
        .font(.callout)
    }
}

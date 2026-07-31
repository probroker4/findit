import Foundation

@MainActor
final class OnboardingViewModel: ObservableObject {
    @Published var hasFullDiskAccess: Bool = PermissionsManager.hasFullDiskAccess()
    @Published var isAppleIntelligenceAvailable: Bool = OnDeviceAIStatus.isAvailable

    let settings: AppSettings

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    func refreshPermissionStatus() {
        hasFullDiskAccess = PermissionsManager.hasFullDiskAccess()
        isAppleIntelligenceAvailable = OnDeviceAIStatus.isAvailable
    }

    func openSystemSettings() {
        PermissionsManager.openFullDiskAccessSettings()
    }

    func openAppleIntelligenceSettings() {
        PermissionsManager.openAppleIntelligenceSettings()
    }

    func finishOnboarding() {
        settings.hasCompletedOnboarding = true
    }
}

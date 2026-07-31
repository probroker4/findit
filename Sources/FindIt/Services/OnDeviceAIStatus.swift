import FoundationModels

/// Wraps SystemLanguageModel.default.availability with a human-readable status for the UI.
enum OnDeviceAIStatus {
    static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        return false
    }

    /// nil when the model is available; otherwise a user-facing explanation of why not.
    static var unavailableMessage: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return "This Mac doesn't support Apple Intelligence."
        case .unavailable(.modelNotReady):
            return "The on-device model is still downloading. Try again in a few minutes."
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Apple Intelligence isn't turned on. Enable it in System Settings > Apple Intelligence & Siri."
        case .unavailable:
            return "Apple Intelligence is unavailable on this Mac right now."
        }
    }

    static var shortStatusText: String {
        isAvailable ? "Apple Intelligence is available" : (unavailableMessage ?? "Apple Intelligence is unavailable")
    }
}

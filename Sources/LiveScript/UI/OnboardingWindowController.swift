import AppKit
import SwiftUI

/// Coordinator managing in-notch Onboarding activation.
/// Conforms to the strict design rule: No external popup windows; all onboarding
/// happens seamlessly inside the macOS Dynamic Notch.
@MainActor
public final class OnboardingWindowController: NSObject {
    public static let shared = OnboardingWindowController()

    private var transcriptionManager: TranscriptionManager?
    private var audioCaptureManager: AudioCaptureManager?
    private var onCompletionCallback: (() -> Void)?

    public override init() {
        super.init()
    }

    public func configure(
        transcriptionManager: TranscriptionManager,
        audioCaptureManager: AudioCaptureManager,
        onCompletion: (() -> Void)? = nil
    ) {
        self.transcriptionManager = transcriptionManager
        self.audioCaptureManager = audioCaptureManager
        self.onCompletionCallback = onCompletion
    }

    /// Activates the in-notch Onboarding walkthrough directly inside the Dynamic Island HUD
    public func showOnboarding(force: Bool = false) {
        AppSettings.shared.isInOnboardingMode = true
        onCompletionCallback?()
    }

    public func closeOnboarding() {
        AppSettings.shared.isInOnboardingMode = false
    }
}

import AppKit
import SwiftUI
import Speech
import ScreenCaptureKit
import CoreGraphics
import AVFoundation

@main
public struct AppEntry {
    @MainActor private static var strongDelegate: AppDelegate?

    @MainActor
    public static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        strongDelegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.regular) // Active foreground macOS application: shows in Dock and Status Bar
        app.run()
    }
}

/// Main application delegate bootstrapping services, HUD panel, and status bar menu
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var audioCaptureManager: AudioCaptureManager!
    private var transcriptionManager: TranscriptionManager!
    private var notchWindowController: NotchWindowController!
    private var statusBarController: StatusBarController!

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)

        initializeServices()
        bootstrapPermissionsAndAudio()
    }

    private func initializeServices() {
        LiveScriptTheme.Typography.registerCustomFonts()

        self.audioCaptureManager = AudioCaptureManager()
        self.transcriptionManager = TranscriptionManager()

        let tm = self.transcriptionManager!

        // 1. Hook unified canonical PCM buffer directly to speech engine (zero MainActor queuing overhead)
        self.audioCaptureManager.onPCMBuffer = { buffer in
            tm.appendPCMBuffer(buffer)
        }

        // 2. Handle audio input source switching (MIC / SYSTEM / BOTH)
        self.audioCaptureManager.onSourceChanged = { [weak self] source in
            Task { @MainActor in
                self?.transcriptionManager.handleSourceChanged(source)
            }
        }

        // 3. Hook live audio amplitude to visualizer
        self.audioCaptureManager.onAudioLevelUpdate = { [weak self] level in
            Task { @MainActor in
                self?.transcriptionManager.updateAudioLevel(level)
            }
        }

        // Initialize HUD Window and Status Item Controller
        self.notchWindowController = NotchWindowController(
            transcriptionManager: transcriptionManager,
            audioCaptureManager: audioCaptureManager
        )

        // Configure Onboarding Window Controller
        OnboardingWindowController.shared.configure(
            transcriptionManager: transcriptionManager,
            audioCaptureManager: audioCaptureManager,
            onCompletion: { [weak self] in
                self?.notchWindowController.setVisibility(true)
            }
        )

        self.statusBarController = StatusBarController(
            transcriptionManager: transcriptionManager,
            audioCaptureManager: audioCaptureManager,
            notchWindowController: notchWindowController
        )
    }

    private func bootstrapPermissionsAndAudio() {
        Task { @MainActor in
            // 1. Immediately request microphone access
            _ = await AVCaptureDevice.requestAccess(for: .audio)

            // 2. Preflight Screen Capture Access
            let screenGranted = CGPreflightScreenCaptureAccess()
            if !screenGranted {
                CGRequestScreenCaptureAccess()
            }

            // 3. Request Speech Recognition Authorization
            let authStatus = SFSpeechRecognizer.authorizationStatus()
            if authStatus != .authorized {
                _ = await transcriptionManager.requestSpeechAuthorization()
            }

            // 4. Start combined audio capture (Mic + System Audio) and live transcription pipeline
            audioCaptureManager.startCapture(source: .combined)
            transcriptionManager.startTranscription(sourceApp: "Mic + System Audio")
            statusBarController.rebuildMenu()

            // 5. Present in-notch onboarding walkthrough seamlessly inside the Dynamic Notch
            notchWindowController.setVisibility(true)
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Clicking the Dock icon brings LiveScript and the Dynamic Notch HUD forward
        notchWindowController.setVisibility(true)
        return true
    }

    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        return statusBarController.buildDockMenu()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        audioCaptureManager?.stopCapture()
        transcriptionManager?.stopTranscription()
    }
}

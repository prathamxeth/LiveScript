import AppKit
import SwiftUI
import Speech
import CoreGraphics

/// Coordinates the NSStatusItem menu in the macOS menu bar.
@MainActor
public final class StatusBarController: NSObject {
    private var statusItem: NSStatusItem?
    private let transcriptionManager: TranscriptionManager
    private let audioCaptureManager: AudioCaptureManager
    private let notchWindowController: NotchWindowController

    private var isHUDVisible: Bool = true

    public init(
        transcriptionManager: TranscriptionManager,
        audioCaptureManager: AudioCaptureManager,
        notchWindowController: NotchWindowController
    ) {
        self.transcriptionManager = transcriptionManager
        self.audioCaptureManager = audioCaptureManager
        self.notchWindowController = notchWindowController
        super.init()

        setupStatusItem()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "waveform.badge.magnifyingglass",
                accessibilityDescription: "LiveScript"
            )
            button.imagePosition = .imageOnly
        }

        self.statusItem = item
        rebuildMenu()
    }

    public func rebuildMenu() {
        let menu = NSMenu()

        // 1. Header & Live Status
        let headerItem = NSMenuItem(
            title: "LiveScript Transcriber",
            action: nil,
            keyEquivalent: ""
        )
        headerItem.attributedTitle = NSAttributedString(
            string: "LiveScript",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]
        )
        menu.addItem(headerItem)

        let targetDesc = AppSettings.shared.isTranslating
            ? "Converting to \(AppSettings.shared.targetLanguage?.flag ?? "") \(AppSettings.shared.targetLanguage?.displayName ?? "")"
            : "Transcribing Original Audio"
        let statusText = transcriptionManager.isRunning
            ? "Status: Live • \(targetDesc)"
            : "Status: Paused"
        let statusMenuItem = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(NSMenuItem.separator())

        // 2. HUD Visibility Toggle
        let toggleHUDItem = NSMenuItem(
            title: isHUDVisible ? "Hide Dynamic Island HUD" : "Show Dynamic Island HUD",
            action: #selector(toggleHUDVisibility),
            keyEquivalent: "h"
        )
        toggleHUDItem.keyEquivalentModifierMask = [.command, .shift]
        toggleHUDItem.target = self
        menu.addItem(toggleHUDItem)

        // 3. Transcription Play / Pause Toggle
        let toggleRecordingItem = NSMenuItem(
            title: transcriptionManager.isRunning ? "Pause Transcription" : "Resume Transcription",
            action: #selector(toggleTranscriptionState),
            keyEquivalent: "p"
        )
        toggleRecordingItem.target = self
        menu.addItem(toggleRecordingItem)

        menu.addItem(NSMenuItem.separator())

        // 4. AI Transcription Engine Selector (Apple Speech vs Google Gemini Live)
        let engineSubmenu = NSMenu()
        let appleEngineItem = NSMenuItem(
            title: "🍎 Apple Speech (On-Device, Zero-Latency)",
            action: #selector(selectAppleEngine),
            keyEquivalent: ""
        )
        appleEngineItem.target = self
        appleEngineItem.state = (AppSettings.shared.transcriptionEngine == .appleSpeech) ? .on : .off
        engineSubmenu.addItem(appleEngineItem)

        let geminiEngineItem = NSMenuItem(
            title: "✨ Google Gemini Live (gemini-2.0-flash-exp)",
            action: #selector(selectGeminiEngine),
            keyEquivalent: ""
        )
        geminiEngineItem.target = self
        geminiEngineItem.state = (AppSettings.shared.transcriptionEngine == .geminiLive) ? .on : .off
        engineSubmenu.addItem(geminiEngineItem)

        engineSubmenu.addItem(NSMenuItem.separator())

        let hasKey = AppSettings.shared.hasValidGeminiKey
        let keyTitle = hasKey ? "🔑 Change Gemini API Key..." : "🔑 Set Gemini API Key..."
        let setKeyItem = NSMenuItem(title: keyTitle, action: #selector(promptForGeminiAPIKey), keyEquivalent: "")
        setKeyItem.target = self
        engineSubmenu.addItem(setKeyItem)

        let getKeyItem = NSMenuItem(title: "🌐 Get Free API Key (Google AI Studio)...", action: #selector(openGeminiAIStudio), keyEquivalent: "")
        getKeyItem.target = self
        engineSubmenu.addItem(getKeyItem)

        let engineTitle = AppSettings.shared.transcriptionEngine == .appleSpeech ? "Apple Speech" : "Gemini Live"
        let engineMenuItem = NSMenuItem(title: "AI Engine: \(engineTitle)", action: nil, keyEquivalent: "")
        engineMenuItem.submenu = engineSubmenu
        menu.addItem(engineMenuItem)

        menu.addItem(NSMenuItem.separator())

        // 5. Convert Audio To Language Submenu (Primary selection)
        let convertSubmenu = NSMenu()
        let originalItem = NSMenuItem(
            title: "⚡ Original Audio (Transcribe - No Conversion)",
            action: #selector(selectSameDisplayLanguage),
            keyEquivalent: ""
        )
        originalItem.target = self
        originalItem.state = (!AppSettings.shared.isTranslating) ? .on : .off
        convertSubmenu.addItem(originalItem)
        convertSubmenu.addItem(NSMenuItem.separator())

        let popularCodes = [
            "en-US", "es-ES", "fr-FR", "de-DE", "hi-IN",
            "zh-CN", "ja-JP", "it-IT", "pt-BR", "ko-KR",
            "ru-RU", "ar-SA"
        ]
        let popularLanguages = popularCodes.compactMap { code in
            LanguageManager.shared.allLanguages.first(where: { $0.localeIdentifier == code })
        }

        for lang in popularLanguages {
            let langItem = NSMenuItem(
                title: "\(lang.flag)  \(lang.displayName)",
                action: #selector(selectDisplayLanguage(_:)),
                keyEquivalent: ""
            )
            langItem.target = self
            langItem.representedObject = lang
            langItem.state = (AppSettings.shared.targetLanguageCode == lang.localeIdentifier) ? .on : .off
            convertSubmenu.addItem(langItem)
        }

        convertSubmenu.addItem(NSMenuItem.separator())

        let allConvertMenu = NSMenu()
        let sortedAll = LanguageManager.shared.allLanguages.sorted { $0.displayName < $1.displayName }
        for lang in sortedAll {
            let langItem = NSMenuItem(
                title: "\(lang.flag)  \(lang.displayName)",
                action: #selector(selectDisplayLanguage(_:)),
                keyEquivalent: ""
            )
            langItem.target = self
            langItem.representedObject = lang
            langItem.state = (AppSettings.shared.targetLanguageCode == lang.localeIdentifier) ? .on : .off
            allConvertMenu.addItem(langItem)
        }
        let allConvertParent = NSMenuItem(title: "🌍 All 65+ Languages A-Z...", action: nil, keyEquivalent: "")
        allConvertParent.submenu = allConvertMenu
        convertSubmenu.addItem(allConvertParent)

        let searchNotchItem = NSMenuItem(
            title: "🔍 Search Languages in Dynamic Notch...",
            action: #selector(openPreferences),
            keyEquivalent: ""
        )
        searchNotchItem.target = self
        convertSubmenu.addItem(searchNotchItem)

        let convertTitle = AppSettings.shared.isTranslating
            ? "Convert Audio To: \(AppSettings.shared.targetLanguage?.flag ?? "") \(AppSettings.shared.targetLanguage?.displayName ?? "")"
            : "Convert Audio To: Original Audio"
        let convertMenuItem = NSMenuItem(title: convertTitle, action: nil, keyEquivalent: "")
        convertMenuItem.submenu = convertSubmenu
        menu.addItem(convertMenuItem)

        menu.addItem(NSMenuItem.separator())

        // 6. System Permissions Status
        let permissionsMenu = NSMenu()

        let screenPermStatus = CGPreflightScreenCaptureAccess()
        let screenItem = NSMenuItem(
            title: screenPermStatus ? "Screen Audio Capture: Granted" : "Screen Audio Capture: Required",
            action: #selector(openScreenCaptureSettings),
            keyEquivalent: ""
        )
        screenItem.target = self
        screenItem.state = screenPermStatus ? .on : .off
        permissionsMenu.addItem(screenItem)

        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        let speechItem = NSMenuItem(
            title: speechStatus == .authorized ? "Speech Recognition: Granted" : "Speech Recognition: Required",
            action: #selector(openSpeechRecognitionSettings),
            keyEquivalent: ""
        )
        speechItem.target = self
        speechItem.state = (speechStatus == .authorized) ? .on : .off
        permissionsMenu.addItem(speechItem)

        let permissionsParentItem = NSMenuItem(title: "Permissions Status", action: nil, keyEquivalent: "")
        permissionsParentItem.submenu = permissionsMenu
        menu.addItem(permissionsParentItem)

        menu.addItem(NSMenuItem.separator())

        // 7. Settings & Setup in Notch
        let prefsItem = NSMenuItem(
            title: "Convert Language & Setup in Notch...",
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        prefsItem.target = self
        menu.addItem(prefsItem)

        let onboardingItem = NSMenuItem(
            title: "✨ Welcome & Quick Start Guide...",
            action: #selector(openOnboarding),
            keyEquivalent: "o"
        )
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        menu.addItem(NSMenuItem.separator())

        // 8. Copy Full Transcript
        let copyItem = NSMenuItem(title: "Copy Full Transcript", action: #selector(copyFullTranscript), keyEquivalent: "c")
        copyItem.target = self
        menu.addItem(copyItem)

        // 9. Clear History
        let clearItem = NSMenuItem(title: "Clear Transcript History", action: #selector(clearHistory), keyEquivalent: "k")
        clearItem.target = self
        menu.addItem(clearItem)

        menu.addItem(NSMenuItem.separator())

        // 10. Quit Application
        let quitItem = NSMenuItem(title: "Quit LiveScript", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        self.statusItem?.menu = menu
    }

    // MARK: - Menu Actions

    @objc private func toggleHUDVisibility() {
        isHUDVisible.toggle()
        notchWindowController.setVisibility(isHUDVisible)
        rebuildMenu()
    }

    @objc private func toggleTranscriptionState() {
        if transcriptionManager.isRunning {
            audioCaptureManager.stopCapture()
            transcriptionManager.stopTranscription()
        } else {
            restartAudioPipeline()
        }
        rebuildMenu()
    }

    private func restartAudioPipeline() {
        audioCaptureManager.startCapture(source: .adaptive)
        transcriptionManager.startTranscription(sourceApp: "Adaptive Audio")
    }

    @objc private func copyFullTranscript() {
        let full = transcriptionManager.history.reversed().map { $0.text }.joined(separator: "\n")
        let active = transcriptionManager.effectiveDisplayText
        let textToCopy = full.isEmpty ? active : "\(full)\n\(active)"
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(textToCopy, forType: .string)
    }

    @objc private func clearHistory() {
        transcriptionManager.clearHistory()
    }

    @objc private func openScreenCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func selectSpokenLanguage(_ sender: NSMenuItem) {
        guard let lang = sender.representedObject as? SupportedLanguage else { return }
        AppSettings.shared.selectedLanguageCode = lang.localeIdentifier
        transcriptionManager.updateLocale(Locale(identifier: lang.localeIdentifier))
        rebuildMenu()
    }

    @objc private func selectDisplayLanguage(_ sender: NSMenuItem) {
        guard let lang = sender.representedObject as? SupportedLanguage else { return }
        AppSettings.shared.targetLanguageCode = lang.localeIdentifier
        rebuildMenu()
    }

    @objc private func selectSameDisplayLanguage() {
        AppSettings.shared.targetLanguageCode = "same"
        transcriptionManager.updateTranslatedText("")
        rebuildMenu()
    }

    @objc private func openPreferences() {
        // Unfolds the setup & language search panel directly in the notch!
        AppSettings.shared.isInOnboardingMode = true
        notchWindowController.setVisibility(true)
    }

    @objc private func openOnboarding() {
        AppSettings.shared.isInOnboardingMode = true
        notchWindowController.setVisibility(true)
    }


    @objc private func openSpeechRecognitionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func selectAppleEngine() {
        transcriptionManager.switchEngine(.appleSpeech)
        rebuildMenu()
    }

    @objc private func selectGeminiEngine() {
        if !AppSettings.shared.hasValidGeminiKey {
            promptForGeminiAPIKey()
        }
        transcriptionManager.switchEngine(.geminiLive)
        rebuildMenu()
    }

    @objc private func promptForGeminiAPIKey() {
        let alert = NSAlert()
        alert.messageText = "Google Gemini API Key"
        alert.informativeText = "Enter your Google Gemini API key to enable real-time Multimodal Live audio transcription (gemini-2.0-flash-exp).\n\nYou can generate a free API key at Google AI Studio."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save Key")
        alert.addButton(withTitle: "Get Free Key")
        alert.addButton(withTitle: "Cancel")

        let inputTextField = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        inputTextField.placeholderString = "Paste AIzaSy... API key"
        inputTextField.stringValue = AppSettings.shared.geminiAPIKey
        alert.accessoryView = inputTextField

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()

        if response == .alertFirstButtonReturn {
            let newKey = inputTextField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            AppSettings.shared.geminiAPIKey = newKey
            if !newKey.isEmpty && AppSettings.shared.transcriptionEngine == .geminiLive {
                transcriptionManager.startTranscription(sourceApp: "Adaptive Audio")
            }
            rebuildMenu()
        } else if response == .alertSecondButtonReturn {
            openGeminiAIStudio()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.promptForGeminiAPIKey()
            }
        }
    }

    @objc private func openGeminiAIStudio() {
        if let url = URL(string: "https://aistudio.google.com/app/apikey") {
            NSWorkspace.shared.open(url)
        }
    }

    public func buildDockMenu() -> NSMenu {
        let dockMenu = NSMenu()

        let toggleHUD = NSMenuItem(
            title: isHUDVisible ? "Hide Dynamic Notch HUD" : "Show Dynamic Notch HUD",
            action: #selector(toggleHUDVisibility),
            keyEquivalent: ""
        )
        toggleHUD.target = self
        dockMenu.addItem(toggleHUD)

        let toggleRecording = NSMenuItem(
            title: transcriptionManager.isRunning ? "Pause Live Transcription" : "Resume Live Transcription",
            action: #selector(toggleTranscriptionState),
            keyEquivalent: ""
        )
        toggleRecording.target = self
        dockMenu.addItem(toggleRecording)

        let onboardingItem = NSMenuItem(
            title: "Welcome & Quick Start Guide...",
            action: #selector(openOnboarding),
            keyEquivalent: ""
        )
        onboardingItem.target = self
        dockMenu.addItem(onboardingItem)

        dockMenu.addItem(NSMenuItem.separator())

        let engineItem = NSMenuItem(
            title: "Engine: \(AppSettings.shared.transcriptionEngine == .appleSpeech ? "Apple Speech (On-Device)" : "Gemini Live")",
            action: nil,
            keyEquivalent: ""
        )
        engineItem.isEnabled = false
        dockMenu.addItem(engineItem)

        let keyItem = NSMenuItem(
            title: "Configure Gemini API Key...",
            action: #selector(promptForGeminiAPIKey),
            keyEquivalent: ""
        )
        keyItem.target = self
        dockMenu.addItem(keyItem)

        return dockMenu
    }

    @objc private func quitApp() {
        audioCaptureManager.stopCapture()
        transcriptionManager.stopTranscription()
        NSApplication.shared.terminate(nil)
    }
}

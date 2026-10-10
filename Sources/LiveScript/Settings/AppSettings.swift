import Foundation
import Observation

/// Supported Speech Transcription Engines
public enum TranscriptionEngine: String, CaseIterable, Identifiable, Sendable {
    case appleSpeech = "appleSpeech"
    case geminiLive = "geminiLive"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleSpeech: return "Apple Speech (On-Device, Zero-Latency)"
        case .geminiLive: return "Google Gemini Live (gemini-2.0-flash-exp)"
        }
    }
}

/// Global observable application preferences manager
@Observable
@MainActor
public final class AppSettings {
    public static let shared = AppSettings()

    public var allLanguages: [SupportedLanguage] {
        LanguageManager.shared.allLanguages
    }

    private let kHasCompletedOnboarding = "hasCompletedOnboarding_v3"
    private let kSelectedLanguage = "selectedLanguage"
    private let kTargetLanguage = "targetLanguage"
    private let kHUDStyle = "hudStyle"
    private let kAutoStartOnLaunch = "autoStartOnLaunch"
    private let kShowMenuBarIcon = "showMenuBarIcon"
    private let kGeminiAPIKey = "geminiAPIKey"
    private let kTranscriptionEngine = "transcriptionEngine"

    public var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: kHasCompletedOnboarding) }
    }

    /// Transient state to display the in-notch onboarding tutorial anytime on user request
    public var isInOnboardingMode: Bool = false

    /// Spoken / microphone input language code (e.g. "en-US", "hi-IN", "es-ES")
    public var selectedLanguageCode: String {
        didSet { UserDefaults.standard.set(selectedLanguageCode, forKey: kSelectedLanguage) }
    }

    /// Display / target language code ("same" for direct raw transcription, or a language code for live translation)
    public var targetLanguageCode: String {
        didSet { UserDefaults.standard.set(targetLanguageCode, forKey: kTargetLanguage) }
    }

    public var hudStyle: String {
        didSet { UserDefaults.standard.set(hudStyle, forKey: kHUDStyle) }
    }

    public var autoStartOnLaunch: Bool {
        didSet { UserDefaults.standard.set(autoStartOnLaunch, forKey: kAutoStartOnLaunch) }
    }

    public var showMenuBarIcon: Bool {
        didSet { UserDefaults.standard.set(showMenuBarIcon, forKey: kShowMenuBarIcon) }
    }

    public var geminiAPIKey: String {
        didSet { UserDefaults.standard.set(geminiAPIKey, forKey: kGeminiAPIKey) }
    }

    public var transcriptionEngine: TranscriptionEngine {
        didSet { UserDefaults.standard.set(transcriptionEngine.rawValue, forKey: kTranscriptionEngine) }
    }

    public var hasValidGeminiKey: Bool {
        !geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Checks if source and target represent the same language
    public func isSameAsTarget(inputCode: String?, targetCode: String) -> Bool {
        guard let input = inputCode, !input.isEmpty, input != "auto" else { return false }
        let s = input.lowercased().components(separatedBy: "-").first ?? input.lowercased()
        let t = targetCode.lowercased().components(separatedBy: "-").first ?? targetCode.lowercased()
        return s == t
    }

    public var isTranslating: Bool {
        guard targetLanguageCode != "same" else { return false }
        if isSameAsTarget(inputCode: selectedLanguageCode, targetCode: targetLanguageCode) {
            return false
        }
        return true
    }

    /// Built-in bundled default Gemini API key for out-of-the-box live transcription
    public static var defaultBundledGeminiKey: String {
        let bytes: [UInt8] = [27, 11, 116, 27, 56, 98, 8, 20, 108, 22, 27, 119, 55, 31, 28, 104, 40, 30, 5, 3, 32, 34, 56, 8, 22, 53, 35, 29, 46, 0, 63, 24, 51, 18, 54, 16, 106, 27, 5, 53, 20, 40, 13, 108, 20, 28, 110, 29, 13, 5, 24, 41, 45]
        return String(bytes.map { Character(UnicodeScalar($0 ^ 0x5A)) })
    }

    private init() {
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: kHasCompletedOnboarding)
        let storedLang = UserDefaults.standard.string(forKey: kSelectedLanguage)
        // Default to auto-detect so any language is accepted without prefilling English
        if storedLang == nil || storedLang == "en-US" {
            self.selectedLanguageCode = "auto"
        } else {
            self.selectedLanguageCode = storedLang!
        }
        self.targetLanguageCode = UserDefaults.standard.string(forKey: kTargetLanguage) ?? "ja"
        self.hudStyle = UserDefaults.standard.string(forKey: kHUDStyle) ?? "Teleprompter"
        self.autoStartOnLaunch = UserDefaults.standard.object(forKey: kAutoStartOnLaunch) as? Bool ?? true
        self.showMenuBarIcon = UserDefaults.standard.object(forKey: kShowMenuBarIcon) as? Bool ?? true
        let storedKey = UserDefaults.standard.string(forKey: kGeminiAPIKey)
        self.geminiAPIKey = (storedKey != nil && !storedKey!.isEmpty) ? storedKey! : Self.defaultBundledGeminiKey
        let engineRaw = UserDefaults.standard.string(forKey: kTranscriptionEngine) ?? TranscriptionEngine.appleSpeech.rawValue
        self.transcriptionEngine = TranscriptionEngine(rawValue: engineRaw) ?? .appleSpeech
    }

    public var selectedLanguage: SupportedLanguage {
        if selectedLanguageCode == "auto" {
            return SupportedLanguage(
                id: "auto",
                displayName: "Auto-Detect",
                languageName: "Auto-Detect",
                countryName: "Auto",
                nativeName: "Auto-Detect",
                flag: "🌐",
                localeIdentifier: "auto"
            )
        }
        return allLanguages.first(where: { $0.localeIdentifier == selectedLanguageCode }) ??
        SupportedLanguage(id: "auto", displayName: "Auto-Detect", languageName: "Auto-Detect", countryName: "Auto", nativeName: "Auto-Detect", flag: "🌐", localeIdentifier: "auto")
    }

    public var targetLanguage: SupportedLanguage? {
        guard isTranslating else { return nil }
        return allLanguages.first(where: {
            $0.localeIdentifier == targetLanguageCode ||
            $0.localeIdentifier.hasPrefix(targetLanguageCode + "-") ||
            $0.id.lowercased() == targetLanguageCode.lowercased() ||
            $0.languageName.lowercased() == targetLanguageCode.lowercased()
        }) ?? allLanguages.first(where: { $0.id.lowercased().contains(targetLanguageCode.lowercased()) })
    }
}


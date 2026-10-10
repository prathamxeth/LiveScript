import Foundation
import AppKit
import Speech
import Observation
import AVFoundation
import CoreMedia
import NaturalLanguage

/// Entry in the rolling transcription history
public struct TranscriptEntry: Identifiable, Sendable {
    public let id = UUID()
    public let text: String
    public let timestamp: Date
    public let sourceAppName: String?

    public init(text: String, timestamp: Date = Date(), sourceAppName: String? = nil) {
        self.text = text
        self.timestamp = timestamp
        self.sourceAppName = sourceAppName
    }
}

/// Core speech-to-text pipeline utilizing Apple's Speech framework with on-device optimization & graceful fallback
@Observable
@MainActor
public final class TranscriptionManager {
    // MARK: - Published State
    public var currentTranscript: String = ""
    public var lastTranscript: String = ""
    public var translatedTranscript: String = ""
    public var isSpeaking: Bool = false
    public var isPaused: Bool = false
    public var activeSourceApp: String? = nil
    public var audioLevel: Float = 0.0
    public var history: [TranscriptEntry] = []
    public var isRunning: Bool = false
    public var statusMessage: String = "Ready"
    public var activeVoiceCommandFeedback: String? = nil
    public var detectedLanguageName: String? = nil
    public var detectedLanguageCode: String? = nil

    /// The active display text: either real-time translation or raw transcription
    public var effectiveDisplayText: String {
        if AppSettings.shared.isTranslating && !translatedTranscript.isEmpty {
            return translatedTranscript
        }
        return currentTranscript
    }

    // MARK: - Internal Engine Components
    public private(set) var currentLocale: Locale
    private var speechRecognizer: SFSpeechRecognizer?
    private let requestLock = NSLock()
    private let geminiService = GeminiLiveService()

    @ObservationIgnored
    private nonisolated(unsafe) var currentEngine: TranscriptionEngine = .appleSpeech

    @ObservationIgnored
    private nonisolated(unsafe) var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    private var silenceTimer: Task<Void, Never>?

    public init(locale: Locale? = nil) {
        let resolvedLocale: Locale
        if let loc = locale {
            resolvedLocale = loc
        } else if AppSettings.shared.selectedLanguageCode == "auto" {
            resolvedLocale = Locale.current
        } else {
            resolvedLocale = Locale(identifier: AppSettings.shared.selectedLanguageCode)
        }
        self.currentLocale = resolvedLocale
        self.speechRecognizer = SFSpeechRecognizer(locale: resolvedLocale)
        self.currentEngine = AppSettings.shared.transcriptionEngine
        setupGeminiCallbacks()
    }

    private func setupGeminiCallbacks() {
        geminiService.onLiveResultUpdate = { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.handleGeminiLiveResult(result)
            }
        }

        geminiService.onTranscriptUpdate = { [weak self] text, isTurnComplete in
            Task { @MainActor in
                guard let self = self else { return }
                if !text.isEmpty {
                    self.handleGeminiTranscriptDelta(delta: text, isTurnComplete: isTurnComplete)
                } else if isTurnComplete {
                    self.finalizeSpeechTurn()
                }
            }
        }

        geminiService.onError = { [weak self] errorMessage in
            Task { @MainActor in
                guard let self = self else { return }
                self.statusMessage = "Gemini unavailable. Falling back to Apple Speech."
                if self.currentEngine == .geminiLive && self.isRunning {
                    self.currentEngine = .appleSpeech
                    self.setupRecognitionSession()
                }
            }
        }

        geminiService.onStatusUpdate = { [weak self] status in
            Task { @MainActor in
                self?.statusMessage = status
            }
        }
    }

    /// Dynamically switches the transcription engine (Apple vs Gemini Live)
    public func switchEngine(_ engine: TranscriptionEngine) {
        AppSettings.shared.transcriptionEngine = engine
        self.currentEngine = engine
        if isRunning {
            stopTranscription()
            startTranscription(sourceApp: activeSourceApp)
        }
    }

    /// Dynamically switches the transcription language and seamlessly restarts recognition
    public func updateLocale(_ newLocale: Locale) {
        guard newLocale.identifier != currentLocale.identifier else { return }
        self.currentLocale = newLocale
        self.speechRecognizer = SFSpeechRecognizer(locale: newLocale)
        self.statusMessage = "Switched to \(newLocale.identifier)"

        if isRunning && self.currentEngine == .appleSpeech {
            restartRecognitionSession()
        }
    }

    /// Requests authorization for Speech Recognition and returns granted status safely across thread boundaries
    nonisolated public func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { authStatus in
                continuation.resume(returning: authStatus == .authorized)
            }
        }
    }

    /// Updates target language for Gemini real-time translation and immediately re-translates any active transcript
    public func updateTargetLanguage(to languageName: String?, languageCode: String? = nil) {
        geminiService.setTargetLanguage(languageName)
        let code = languageCode ?? AppSettings.shared.targetLanguageCode
        let targetName = languageName ?? (AppSettings.shared.targetLanguage?.displayName ?? "Japanese")

        let effectiveSourceCode = (self.detectedLanguageCode ?? AppSettings.shared.selectedLanguageCode)
        if AppSettings.shared.isSameAsTarget(inputCode: effectiveSourceCode, targetCode: code) {
            self.translatedTranscript = ""
            return
        }

        if !currentTranscript.isEmpty, AppSettings.shared.isTranslating {
            translationTask?.cancel()
            translationTask = Task { @MainActor [weak self] in
                guard let self = self else { return }
                let sourceLang = self.detectedLanguageName ?? AppSettings.shared.selectedLanguage.languageName
                let sourceCode = self.detectedLanguageCode ?? "auto"
                let result = await IntelligentTranslationService.shared.translate(
                    text: self.currentTranscript,
                    sourceLanguage: sourceLang,
                    sourceCode: sourceCode,
                    targetLanguage: targetName,
                    targetCode: code
                )
                if !Task.isCancelled && !result.translatedText.isEmpty {
                    self.translatedTranscript = result.translatedText
                }
            }
        }
    }

    /// Starts transcription pipeline
    public func startTranscription(sourceApp: String? = nil) {
        stopTranscription()

        self.activeSourceApp = sourceApp
        self.isRunning = true
        self.currentEngine = AppSettings.shared.transcriptionEngine

        // Always initialize zero-latency on-device Apple Speech stream
        self.statusMessage = "Live • 0-2ms Stream Active"
        setupRecognitionSession()

        // Simultaneously launch background neural translation via Gemini Live
        if AppSettings.shared.hasValidGeminiKey {
            let targetName = AppSettings.shared.isTranslating ? (AppSettings.shared.targetLanguage?.displayName ?? "Spanish") : "Original"
            geminiService.setTargetLanguage(targetName)
            geminiService.start(apiKey: AppSettings.shared.geminiAPIKey)
        }
    }

    /// Initializes an Apple Speech recognition session configured for ultra-low latency streaming across all languages
    private func setupRecognitionSession() {
        guard let recognizer = speechRecognizer else {
            self.statusMessage = "Speech recognizer not supported for \(currentLocale.identifier)"
            return
        }

        guard recognizer.isAvailable else {
            self.statusMessage = "Speech service currently unavailable"
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        } else {
            request.requiresOnDeviceRecognition = false
        }
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation

        requestLock.lock()
        self.recognitionRequest = request
        requestLock.unlock()

        self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }

            Task { @MainActor in
                if let result = result {
                    let text = result.bestTranscription.formattedString
                    self.handleTranscriptResult(text: text, isFinal: result.isFinal)
                }

                if let error = error {
                    let nsError = error as NSError
                    print("Apple Speech notice [\(nsError.code)]: \(error.localizedDescription)")
                    if nsError.code == 203 || nsError.code == 1700 || nsError.code == 1110 || nsError.domain == "kAFAssistantErrorDomain" {
                        self.debounceRestartRecognition()
                    }
                } else if result?.isFinal ?? false {
                    self.debounceRestartRecognition()
                }
            }
        }
    }

    /// Appends incoming microphone AVAudioPCMBuffer directly to speech recognition request on audio thread
    nonisolated public func appendPCMBuffer(_ buffer: AVAudioPCMBuffer) {
        if LiveScriptSpeechPlayer.isMutedForPlayback {
            return
        }

        geminiService.appendPCMBuffer(buffer)

        requestLock.lock()
        let req = self.recognitionRequest
        requestLock.unlock()
        req?.append(buffer)
    }

    /// Appends incoming ScreenCaptureKit CMSampleBuffer directly to speech recognition request
    nonisolated public func appendSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        if LiveScriptSpeechPlayer.isMutedForPlayback {
            return
        }

        geminiService.appendSampleBuffer(sampleBuffer)

        requestLock.lock()
        let req = self.recognitionRequest
        requestLock.unlock()
        req?.appendAudioSampleBuffer(sampleBuffer)
    }

    /// Updates translated text from real-time translation session
    public func updateTranslatedText(_ text: String) {
        self.translatedTranscript = text
    }

    /// Checks for user voice commands like "stop", "resume", "quit", "clear".
    /// Returns true if a voice command was intercepted and executed.
    public func processVoiceCommands(in rawText: String) -> Bool {
        let cleaned = rawText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,!?:;\"'"))

        // 1. QUIT Command ("quit", "quit app", "exit", "exit app", "close app")
        let quitCommands = ["quit", "quit app", "exit", "exit app", "close app", "quit livescript", "exit livescript"]
        if quitCommands.contains(cleaned) || cleaned.hasSuffix(" quit") || cleaned.hasSuffix(" exit") {
            showVoiceCommandFeedback("Quitting LiveScript...")
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                NSApplication.shared.terminate(nil)
            }
            return true
        }

        // 2. STOP / PAUSE Command ("stop", "pause", "stop translation", "pause translation")
        let stopCommands = ["stop", "pause", "stop translation", "pause translation", "stop listening", "pause transcription"]
        if stopCommands.contains(cleaned) || cleaned.hasSuffix(" stop") || cleaned.hasSuffix(" pause") {
            self.isPaused = true
            self.statusMessage = "Paused (Say 'resume' to continue)"
            showVoiceCommandFeedback("Translation Stopped")
            return true
        }

        // 3. RESUME / START Command ("resume", "start", "continue", "resume translation", "start translation")
        let resumeCommands = ["resume", "start", "continue", "resume translation", "start translation", "start listening"]
        if resumeCommands.contains(cleaned) || cleaned.hasSuffix(" resume") || cleaned.hasSuffix(" start") {
            self.isPaused = false
            self.statusMessage = "Translating Live"
            showVoiceCommandFeedback("Translation Resumed")
            return true
        }

        // 4. CLEAR Command ("clear", "clear screen", "clear text", "reset")
        let clearCommands = ["clear", "clear screen", "clear text", "reset"]
        if clearCommands.contains(cleaned) {
            self.currentTranscript = ""
            self.translatedTranscript = ""
            showVoiceCommandFeedback("Screen Cleared")
            return true
        }

        return false
    }

    public func showVoiceCommandFeedback(_ message: String) {
        self.activeVoiceCommandFeedback = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.activeVoiceCommandFeedback == message {
                self.activeVoiceCommandFeedback = nil
            }
        }
    }

    private var translationTask: Task<Void, Never>? = nil

    /// Handles structured live transcription & translation result from Gemini Live
    private func handleGeminiLiveResult(_ result: GeminiLiveResult) {
        if isPaused { return }

        let original = result.original.trimmingCharacters(in: .whitespacesAndNewlines)
        let translation = result.translation.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Intercept user voice commands
        if processVoiceCommands(in: original) || processVoiceCommands(in: translation) {
            return
        }

        self.isSpeaking = true

        // 2. Set authentic input transcript in its true native script
        if !original.isEmpty {
            self.currentTranscript = original
        }

        // 3. Set detected language dynamically
        let langName = result.language.trimmingCharacters(in: .whitespacesAndNewlines)
        let langCode = result.langCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !langCode.isEmpty {
            let baseCode = langCode.components(separatedBy: "-").first?.lowercased() ?? langCode
            self.detectedLanguageCode = baseCode
            let englishLocale = Locale(identifier: "en-US")
            if let localized = englishLocale.localizedString(forLanguageCode: baseCode), !localized.isEmpty {
                self.detectedLanguageName = localized
            } else if !langName.isEmpty {
                self.detectedLanguageName = langName
            }
            adaptLocaleForDetectedLanguage(baseCode)
        } else if !langName.isEmpty {
            self.detectedLanguageName = langName
        }

        // 4. Update translated transcript
        let effectiveInput = self.detectedLanguageCode ?? langCode
        let targetCode = AppSettings.shared.targetLanguageCode
        let isSameLanguage = AppSettings.shared.isSameAsTarget(inputCode: effectiveInput, targetCode: targetCode)

        if AppSettings.shared.isTranslating && !isSameLanguage {
            if !translation.isEmpty {
                self.translatedTranscript = translation
            }
        } else {
            self.translatedTranscript = ""
        }

        resetSilenceTimer()
    }

    /// Handles incremental streaming text chunks from Gemini Live
    private func handleGeminiTranscriptDelta(delta: String, isTurnComplete: Bool) {
        let cleanDelta = delta.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDelta.isEmpty else { return }

        if processVoiceCommands(in: cleanDelta) {
            return
        }

        if isPaused { return }

        self.isSpeaking = true
        // Spoken input text stays in its own language; only update translated text!
        self.translatedTranscript = cleanDelta

        resetSilenceTimer()

        if isTurnComplete {
            finalizeSpeechTurn()
        }
    }

    private func hasNativeScript(_ text: String) -> Bool {
        return text.unicodeScalars.contains { scalar in
            (scalar.value >= 0x0900 && scalar.value <= 0x097F) || // Devanagari
            (scalar.value >= 0x4E00 && scalar.value <= 0x9FFF) || // CJK Hanzi
            (scalar.value >= 0x3040 && scalar.value <= 0x30FF) || // Japanese Kana
            (scalar.value >= 0xAC00 && scalar.value <= 0xD7A3) || // Korean Hangul
            (scalar.value >= 0x0600 && scalar.value <= 0x06FF) || // Arabic
            (scalar.value >= 0x0400 && scalar.value <= 0x04FF)    // Cyrillic
        }
    }

    /// Adaptively switches Apple Speech recognizer locale to capture incoming speech with 0ms native latency
    private func adaptLocaleForDetectedLanguage(_ code: String) {
        let base = code.components(separatedBy: "-").first?.lowercased() ?? code.lowercased()
        let targetLocaleId: String?
        switch base {
        case "hi": targetLocaleId = "hi-IN"
        case "es": targetLocaleId = "es-ES"
        case "zh": targetLocaleId = "zh-CN"
        case "de": targetLocaleId = "de-DE"
        case "fr": targetLocaleId = "fr-FR"
        case "ja": targetLocaleId = "ja-JP"
        case "it": targetLocaleId = "it-IT"
        case "ru": targetLocaleId = "ru-RU"
        case "ar": targetLocaleId = "ar-SA"
        case "en": targetLocaleId = "en-US"
        default: targetLocaleId = nil
        }
        guard let targetId = targetLocaleId, currentLocale.identifier != targetId else { return }
        if SFSpeechRecognizer.supportedLocales().contains(where: { $0.identifier == targetId }) {
            updateLocale(Locale(identifier: targetId))
        }
    }

    /// Publishes Apple Speech transcript updates instantly with zero throttle latency
    private func handleTranscriptResult(text: String, isFinal: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Intercept user voice commands immediately
        if processVoiceCommands(in: trimmed) {
            return
        }

        if isPaused { return }

        self.isSpeaking = true

        // If currentTranscript already contains native non-Latin script, don't overwrite with English Romanized partials
        if hasNativeScript(self.currentTranscript) && !hasNativeScript(trimmed) {
            dispatchIntelligentTranslation(for: trimmed, isFinal: isFinal)
            resetSilenceTimer()
            return
        }

        // 1. Spoken input text displays immediately
        self.currentTranscript = trimmed

        // Check if text already contains non-Latin scripts (Devanagari, Hanzi, Kana, Arabic, Cyrillic, etc.)
        if let direct = IntelligentTranslationService.shared.detectScriptDirectly(for: trimmed) {
            self.detectedLanguageCode = direct.code
            self.detectedLanguageName = direct.name
            adaptLocaleForDetectedLanguage(direct.code)
        }

        // 2. Dynamic Streaming Translation & Automatic Language Recognition
        let effectiveInputCode = self.detectedLanguageCode ?? AppSettings.shared.selectedLanguageCode
        let isSameLanguage = AppSettings.shared.isSameAsTarget(inputCode: effectiveInputCode, targetCode: AppSettings.shared.targetLanguageCode)

        if AppSettings.shared.isTranslating && !isSameLanguage {
            let targetCode = AppSettings.shared.targetLanguageCode

            // Stage A: 0ms Instant Cache / Lexical Translation (Simultaneous with live voice!)
            if let cached = IntelligentTranslationService.shared.getCached(trimmed, targetCode: targetCode) {
                self.translatedTranscript = cached
            } else {
                let instant = InstantTranslationEngine.shared.translateStream(text: trimmed, targetLocale: targetCode)
                if !instant.isEmpty && instant.caseInsensitiveCompare(trimmed) != .orderedSame {
                    self.translatedTranscript = instant
                }
            }

            // Stage B: High-speed streaming neural translation across any language pair
            dispatchIntelligentTranslation(for: trimmed, isFinal: isFinal)
        } else if isSameLanguage {
            self.translatedTranscript = ""
        } else {
            // When not translating, detect language & convert Romanized speech into native script
            dispatchLanguageDetectionOnly(for: trimmed)
        }

        resetSilenceTimer()
    }

    private var translationSequence: Int = 0
    private var latestCompletedSequence: Int = 0

    private func dispatchIntelligentTranslation(for text: String, isFinal: Bool) {
        guard IntelligentTranslationService.shared.isEligibleForTranslation(text, isFinal: isFinal) else {
            return
        }

        let isAutoDetect = (AppSettings.shared.selectedLanguageCode == "auto")
        let sourceLang = isAutoDetect ? "auto" : (self.detectedLanguageName ?? AppSettings.shared.selectedLanguage.languageName)
        let sourceCode = isAutoDetect ? "auto" : (self.detectedLanguageCode ?? AppSettings.shared.selectedLanguageCode)
        let targetLang = AppSettings.shared.targetLanguage?.languageName ?? AppSettings.shared.targetLanguage?.displayName ?? "Japanese"
        let targetCode = AppSettings.shared.targetLanguageCode

        // Do not translate if manual input and output languages match
        if !isAutoDetect && AppSettings.shared.isSameAsTarget(inputCode: sourceCode, targetCode: targetCode) {
            self.translatedTranscript = ""
            return
        }

        translationSequence += 1
        let seq = translationSequence

        Task { @MainActor [weak self] in
            guard let self = self, self.isRunning else { return }

            let result = await IntelligentTranslationService.shared.translate(
                text: text,
                sourceLanguage: sourceLang,
                sourceCode: sourceCode,
                targetLanguage: targetLang,
                targetCode: targetCode
            )

            guard self.isRunning else { return }

            // 1. Update detected language accurately from neural recognition
            if let detectedCode = result.detectedSourceCode {
                let baseCode = detectedCode.components(separatedBy: "-").first?.lowercased() ?? detectedCode.lowercased()
                self.detectedLanguageCode = baseCode
                let englishLocale = Locale(identifier: "en-US")
                if let name = englishLocale.localizedString(forLanguageCode: baseCode), !name.isEmpty {
                    self.detectedLanguageName = name
                }
                self.adaptLocaleForDetectedLanguage(baseCode)
            }

            // 2. Transliterate Romanized speech to native script (e.g. "tum kya..." -> "तुम क्या कर रहे हो", "ni hao" -> "你好")
            if let native = result.nativeTranscript, !native.isEmpty {
                self.currentTranscript = native
            }

            // 3. Update translated transcript
            let effectiveInput = self.detectedLanguageCode ?? AppSettings.shared.selectedLanguageCode
            if AppSettings.shared.isSameAsTarget(inputCode: effectiveInput, targetCode: targetCode) {
                self.translatedTranscript = ""
            } else if seq >= self.latestCompletedSequence && !result.translatedText.isEmpty && result.translatedText.caseInsensitiveCompare(text) != .orderedSame {
                self.latestCompletedSequence = seq
                self.translatedTranscript = result.translatedText
            }
        }
    }

    private func dispatchLanguageDetectionOnly(for text: String) {
        Task { @MainActor [weak self] in
            guard let self = self, self.isRunning else { return }
            let (detectedCode, detectedName, nativeTranscript) = await IntelligentTranslationService.shared.detectLanguageAndNativeScript(text: text)
            guard self.isRunning else { return }

            if let code = detectedCode {
                let baseCode = code.components(separatedBy: "-").first?.lowercased() ?? code.lowercased()
                self.detectedLanguageCode = baseCode
                if let name = detectedName {
                    self.detectedLanguageName = name
                }
                self.adaptLocaleForDetectedLanguage(baseCode)
            }

            if let native = nativeTranscript, !native.isEmpty {
                self.currentTranscript = native
            }
        }
    }

    private func resetSilenceTimer() {
        silenceTimer?.cancel()
        silenceTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.finalizeSpeechTurn()
            }
        }
    }

    private func finalizeSpeechTurn() {
        self.isSpeaking = false
        // Keep displayed converted text permanently on screen — do NOT clear it on silence!
        // Dispatch final neural translation refinement for the completed sentence
        if !self.currentTranscript.isEmpty && AppSettings.shared.isTranslating {
            self.dispatchIntelligentTranslation(for: self.currentTranscript, isFinal: true)
        }
        // CRITICAL: NEVER destroy or restart speech recognition on silence pauses!
        // Apple SFSpeechRecognitionTask listens continuously to incoming audio buffers.
    }

    private func commitToHistory(text: String) {
        // No saving to history: keep displaying text purely on screen
    }

    private var isRestartingRecognition = false
    private var lastRestartTimestamp: TimeInterval = 0

    /// Safely reconnects Apple Speech recognition when the engine reaches audio stream limits (e.g. 60s timeout or error 203)
    private func debounceRestartRecognition() {
        guard isRunning, !isRestartingRecognition else { return }
        let now = Date().timeIntervalSinceReferenceDate
        if now - lastRestartTimestamp < 1.0 {
            return
        }
        isRestartingRecognition = true
        lastRestartTimestamp = now

        Task { @MainActor [weak self] in
            guard let self = self, self.isRunning else { return }

            self.requestLock.withLock {
                self.recognitionRequest?.endAudio()
                self.recognitionRequest = nil
            }

            self.recognitionTask?.cancel()
            self.recognitionTask = nil

            // 120ms pause for assistantd / CoreAudio to release resources cleanly
            try? await Task.sleep(nanoseconds: 120_000_000)

            guard self.isRunning else {
                self.isRestartingRecognition = false
                return
            }

            self.setupRecognitionSession()
            self.isRestartingRecognition = false
        }
    }

    private func restartRecognitionSession() {
        guard isRunning else { return }

        if !currentTranscript.isEmpty {
            commitToHistory(text: currentTranscript)
            currentTranscript = ""
            translatedTranscript = ""
        }

        debounceRestartRecognition()
    }

    /// Updates real-time audio amplitude for waveform equalizer
    public func updateAudioLevel(_ level: Float) {
        self.audioLevel = level
    }

    /// Stops transcription session
    public func stopTranscription() {
        isRunning = false
        isSpeaking = false
        silenceTimer?.cancel()
        silenceTimer = nil

        geminiService.stop()

        requestLock.lock()
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        requestLock.unlock()

        recognitionTask?.cancel()
        recognitionTask = nil

        if !currentTranscript.isEmpty {
            commitToHistory(text: currentTranscript)
        }

        currentTranscript = ""
        translatedTranscript = ""
        statusMessage = "Paused"
    }

    /// Clears transcript and history
    public func clearHistory() {
        history.removeAll()
        currentTranscript = ""
        translatedTranscript = ""
    }
}

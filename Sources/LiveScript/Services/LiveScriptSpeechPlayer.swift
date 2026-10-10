import AVFoundation
import SwiftUI

/// Simple macOS Speech Synthesizer manager for spoken translation playback
@MainActor
public final class LiveScriptSpeechPlayer: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    public static let shared = LiveScriptSpeechPlayer()
    public static nonisolated(unsafe) var isMutedForPlayback: Bool = false

    private let synthesizer = AVSpeechSynthesizer()
    @Published public var isSpeaking: Bool = false
    @Published public var currentSpeakingText: String = ""

    override private init() {
        super.init()
        synthesizer.delegate = self
    }

    public func togglePlayback(text: String, languageCode: String? = nil) {
        if isSpeaking {
            stop()
        } else {
            speak(text: text, languageCode: languageCode)
        }
    }

    public func speak(text: String, languageCode: String? = nil) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        LiveScriptSpeechPlayer.isMutedForPlayback = true

        let utterance = AVSpeechUtterance(string: text)
        if let code = languageCode, !code.isEmpty {
            utterance.voice = AVSpeechSynthesisVoice(language: code)
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate

        currentSpeakingText = text
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        LiveScriptSpeechPlayer.isMutedForPlayback = false
        isSpeaking = false
        currentSpeakingText = ""
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        LiveScriptSpeechPlayer.isMutedForPlayback = false
        Task { @MainActor in
            self.isSpeaking = false
            self.currentSpeakingText = ""
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        LiveScriptSpeechPlayer.isMutedForPlayback = false
        Task { @MainActor in
            self.isSpeaking = false
            self.currentSpeakingText = ""
        }
    }
}

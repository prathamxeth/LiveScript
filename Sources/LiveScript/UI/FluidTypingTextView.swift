import SwiftUI
import NaturalLanguage

/// Ultra-smooth fluid typing text view for LiveScript Dynamic Island HUD.
/// Features:
/// - Progressive fluid character/word reveal with adaptive high-frequency pacing.
/// - Dynamic "current word enlargement" (karaoke / teleprompter magnification effect) as seen in Apple Dynamic Island & Pin video.
/// - Universal language word-boundary detection using Apple's NaturalLanguage NLTokenizer (works seamlessly with English, Hindi, Japanese, German, Spanish, etc.).
/// - Native multiline text wrapping, font styling, and high-contrast color adaptation.
public struct FluidTypingTextView: View {
    public let text: String
    public let isSpeaking: Bool
    public let isItalic: Bool
    public let baseFontSize: CGFloat
    public let enlargedFontSize: CGFloat
    public let primaryColor: Color
    public let isDarkMode: Bool

    @State private var displayedCount: Int = 0
    @State private var isTyping: Bool = false
    @State private var typingTask: Task<Void, Never>? = nil

    public init(
        text: String,
        isSpeaking: Bool = false,
        isItalic: Bool = false,
        baseFontSize: CGFloat = 19.0,
        enlargedFontSize: CGFloat = 22.5,
        primaryColor: Color = .white,
        isDarkMode: Bool = true
    ) {
        self.text = text
        self.isSpeaking = isSpeaking
        self.isItalic = isItalic
        self.baseFontSize = baseFontSize
        self.enlargedFontSize = enlargedFontSize
        self.primaryColor = primaryColor
        self.isDarkMode = isDarkMode
    }

    public var body: some View {
        Text(formattedAttributedString)
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .animation(LiveScriptTheme.AnimationSprings.snappy, value: displayedCount)
            .animation(LiveScriptTheme.AnimationSprings.snappy, value: isSpeaking)
            .onAppear {
                handleTextUpdate(newText: text, oldText: "")
            }
            .onChange(of: text) { oldVal, newVal in
                handleTextUpdate(newText: newVal, oldText: oldVal)
            }
            .onChange(of: isSpeaking) { _, speaking in
                if speaking {
                    typingTask?.cancel()
                    let cleanLen = text.trimmingCharacters(in: .whitespacesAndNewlines).count
                    displayedCount = cleanLen
                    isTyping = false
                }
            }
            .onDisappear {
                typingTask?.cancel()
            }
    }

    private var isCurrentWordActive: Bool {
        isSpeaking || isTyping
    }

    private var formattedAttributedString: AttributedString {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty, displayedCount > 0 else {
            return AttributedString("")
        }

        let safeCount = min(displayedCount, cleanText.count)
        let visibleString = String(cleanText.prefix(safeCount))
        guard !visibleString.isEmpty else { return AttributedString("") }

        var attr = AttributedString(visibleString)
        let baseFont: Font = isItalic ?
            LiveScriptTheme.Typography.translatedFont(size: baseFontSize, weight: .semibold, isItalic: true) :
            LiveScriptTheme.Typography.inputFont(size: baseFontSize, weight: .bold)

        attr.font = baseFont
        attr.foregroundColor = primaryColor.opacity(0.88)

        // Enlarge current word if actively speaking or fluidly typing
        if isCurrentWordActive {
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = visibleString
            var lastTokenRange: Range<String.Index>?

            tokenizer.enumerateTokens(in: visibleString.startIndex..<visibleString.endIndex) { range, _ in
                lastTokenRange = range
                return true
            }

            if let lastRange = lastTokenRange,
               let attrRange = Range(lastRange, in: attr) {
                let enlargedFont: Font = isItalic ?
                    LiveScriptTheme.Typography.translatedFont(size: enlargedFontSize, weight: .bold, isItalic: true) :
                    LiveScriptTheme.Typography.inputFont(size: enlargedFontSize, weight: .heavy)

                attr[attrRange].font = enlargedFont
                attr[attrRange].foregroundColor = isDarkMode ? Color.white : primaryColor
            }
        }

        return attr
    }

    private func handleTextUpdate(newText: String, oldText: String) {
        typingTask?.cancel()

        let trimmedNew = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLength = trimmedNew.count

        guard targetLength > 0 else {
            displayedCount = 0
            isTyping = false
            return
        }

        // Live spoken speech streams word-by-word directly from recognition engine.
        // Render immediately with 0ms lag so words keep up perfectly with the voice.
        if isSpeaking {
            displayedCount = targetLength
            isTyping = false
            return
        }

        // Check if newText continues the currently displayed prefix
        let currentPrefix = String(trimmedNew.prefix(displayedCount))
        if !oldText.isEmpty && !trimmedNew.hasPrefix(currentPrefix) {
            // Context jump / new sentence: start fresh
            displayedCount = min(1, targetLength)
        }

        if displayedCount >= targetLength {
            isTyping = false
            return
        }

        isTyping = true
        typingTask = Task { @MainActor in
            while displayedCount < targetLength {
                guard !Task.isCancelled else { return }

                let remaining = targetLength - displayedCount
                let step: Int
                let sleepNanos: UInt64

                if remaining > 30 {
                    step = 4
                    sleepNanos = 8_000_000 // 8ms fast catch-up
                } else if remaining > 15 {
                    step = 3
                    sleepNanos = 10_000_000 // 10ms
                } else {
                    step = 2
                    sleepNanos = 12_000_000 // 12ms fluid typewriter
                }

                displayedCount = min(targetLength, displayedCount + step)
                try? await Task.sleep(nanoseconds: sleepNanos)
            }
            isTyping = false
        }
    }
}

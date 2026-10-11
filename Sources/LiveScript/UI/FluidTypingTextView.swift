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
            .onAppear {
                displayedCount = text.trimmingCharacters(in: .whitespacesAndNewlines).count
            }
            .onChange(of: text) { _, newVal in
                displayedCount = newVal.trimmingCharacters(in: .whitespacesAndNewlines).count
            }
            .onChange(of: isSpeaking) { _, _ in
                displayedCount = text.trimmingCharacters(in: .whitespacesAndNewlines).count
            }
    }

    private var isCurrentWordActive: Bool {
        isSpeaking || !text.isEmpty
    }

    private var formattedAttributedString: AttributedString {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty else {
            return AttributedString("")
        }

        var attr = AttributedString(cleanText)
        let baseFont: Font = isItalic ?
            LiveScriptTheme.Typography.translatedFont(size: baseFontSize, weight: .semibold, isItalic: true) :
            LiveScriptTheme.Typography.inputFont(size: baseFontSize, weight: .bold)

        attr.font = baseFont
        attr.foregroundColor = primaryColor.opacity(0.88)

        // Enlarge current word if actively speaking or has live text
        if isCurrentWordActive {
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = cleanText
            var lastTokenRange: Range<String.Index>?

            tokenizer.enumerateTokens(in: cleanText.startIndex..<cleanText.endIndex) { range, _ in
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
}

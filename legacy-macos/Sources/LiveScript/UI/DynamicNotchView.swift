import SwiftUI
import CoreGraphics

/// Ultra-Sleek Dynamic Notch Translation Interface
/// Exactly matching the reference video (Pin 769341548887120651):
/// - Pure OLED black notch canvas with NO outer boundary border.
/// - Collapsed State: "English Listening" on left, horizontal fluid stardust beam in center, "Japanese 聞き取り中" on right.
/// - Expanded State: Pure white input transcript, thin divider line, light cyan translated text, and circular play/pause button.
/// - Pills: White text for input language and light cyan for translated language.
/// - Perfectly spaced margins equidistant from all outer boundaries.
public struct DynamicNotchView: View {
    @Bindable var transcriptionManager: TranscriptionManager
    let audioCaptureManager: AudioCaptureManager
    let hasHardwareNotch: Bool
    var onFrameUpdated: ((CGRect) -> Void)?

    private var settings = AppSettings.shared
    @ObservedObject private var speechPlayer = LiveScriptSpeechPlayer.shared

    // Interactive states
    @State private var isHovered: Bool = false
    @State private var showLanguagePicker: Bool = false
    @State private var pulsePhase: Bool = false
    @State private var hoverCollapseTask: Task<Void, Never>? = nil

    let physicalNotchWidth: CGFloat
    let physicalNotchHeight: CGFloat

    public init(
        transcriptionManager: TranscriptionManager,
        audioCaptureManager: AudioCaptureManager,
        hasHardwareNotch: Bool,
        physicalNotchWidth: CGFloat = 179,
        physicalNotchHeight: CGFloat = 32,
        onFrameUpdated: ((CGRect) -> Void)? = nil
    ) {
        self.transcriptionManager = transcriptionManager
        self.audioCaptureManager = audioCaptureManager
        self.hasHardwareNotch = hasHardwareNotch
        self.physicalNotchWidth = physicalNotchWidth
        self.physicalNotchHeight = physicalNotchHeight
        self.onFrameUpdated = onFrameUpdated
    }

    /// Determines if onboarding is active
    private var isOnboardingActive: Bool {
        !settings.hasCompletedOnboarding || settings.isInOnboardingMode
    }

    /// Determines if the HUD is expanded
    private var isExpanded: Bool {
        isOnboardingActive || isHovered || showLanguagePicker || !transcriptionManager.currentTranscript.isEmpty || transcriptionManager.isSpeaking
    }

    private var targetWidth: CGFloat {
        if isOnboardingActive {
            return 490
        } else if isExpanded {
            return 540
        } else {
            return hasHardwareNotch ? max(physicalNotchWidth + 240, 440) : 420
        }
    }

    private var collapsedHeight: CGFloat {
        hasHardwareNotch ? max(physicalNotchHeight + 6, 38) : 38
    }

    /// Explicit top padding ensuring content is rendered completely BELOW the hardware Mac camera cutout
    private var contentTopPadding: CGFloat {
        if isOnboardingActive {
            return hasHardwareNotch ? max(physicalNotchHeight, 34) + 12 : 24
        } else {
            return 4
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // Inner Content Stack
                VStack(spacing: 0) {
                    if isExpanded {
                        if isOnboardingActive {
                            InNotchOnboardingView {
                                withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                                    settings.isInOnboardingMode = false
                                    settings.hasCompletedOnboarding = true
                                }
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        } else {
                            focusedTranslationView
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    } else {
                        // Collapsed Video Notch Bar (English Listening ➔ Japanese 聞き取り中)
                        primaryNotchBar
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, isExpanded ? 18 : 12)
                .padding(.top, contentTopPadding)
                .padding(.bottom, isExpanded ? (isOnboardingActive ? 16 : 12) : 4)
                .frame(width: targetWidth)
                .frame(minHeight: isExpanded ? (isOnboardingActive ? 180 : nil) : collapsedHeight)
                .background(notchBackground)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .preference(key: NotchFramePreferenceKey.self, value: geo.frame(in: .named("NotchRoot")))
                    }
                )
            }
            .animation(LiveScriptTheme.AnimationSprings.fluidIsland, value: isExpanded)
            .animation(LiveScriptTheme.AnimationSprings.fluidIsland, value: isOnboardingActive)
            .animation(LiveScriptTheme.AnimationSprings.fluidIsland, value: showLanguagePicker)
            .animation(LiveScriptTheme.AnimationSprings.fluidIsland, value: targetWidth)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .coordinateSpace(name: "NotchRoot")
        .onHover { hovering in
            handleHoverChanged(hovering)
        }
        .onPreferenceChange(NotchFramePreferenceKey.self) { rect in
            onFrameUpdated?(rect)
        }
        .onAppear {
            let targetName = settings.isTranslating ? (settings.targetLanguage?.displayName ?? "Japanese") : "Original"
            transcriptionManager.updateTargetLanguage(to: targetName)
        }
        .onChange(of: settings.targetLanguageCode) { _, _ in
            let targetName = settings.isTranslating ? (settings.targetLanguage?.displayName ?? "Japanese") : "Original"
            transcriptionManager.updateTargetLanguage(to: targetName)
        }
    }

    // MARK: - Hover Collapse Handler
    private func handleHoverChanged(_ hovering: Bool) {
        if hovering {
            hoverCollapseTask?.cancel()
            hoverCollapseTask = nil
            withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                isHovered = true
            }
        } else {
            if isOnboardingActive || showLanguagePicker || !transcriptionManager.currentTranscript.isEmpty {
                return
            }
            hoverCollapseTask?.cancel()
            hoverCollapseTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                    self.isHovered = false
                    self.showLanguagePicker = false
                }
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    private var isDarkMode: Bool { colorScheme == .dark }

    private var notchBackgroundImage: NSImage? {
        if let bundlePath = Bundle.main.path(forResource: "NotchBackground", ofType: "png") {
            return NSImage(contentsOfFile: bundlePath)
        }
        let cwdPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/NotchBackground.png")
            .path
        return NSImage(contentsOfFile: cwdPath)
    }

    private var primaryInputTextColor: Color {
        isDarkMode ? Color.white : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    private var secondaryInputTextColor: Color {
        isDarkMode ? Color.white.opacity(0.70) : Color.black.opacity(0.65)
    }

    private var primaryTranslatedTextColor: Color {
        isDarkMode ? LiveScriptTheme.Colors.warmWhite3000K : Color(red: 0.42, green: 0.25, blue: 0.10)
    }

    private var secondaryTranslatedTextColor: Color {
        isDarkMode ? LiveScriptTheme.Colors.warmWhite3000K.opacity(0.85) : Color(red: 0.42, green: 0.25, blue: 0.10).opacity(0.85)
    }

    private var pillBackground: Color {
        isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    }

    private var pillSelectedBackground: Color {
        isDarkMode ? Color.white.opacity(0.20) : Color.black.opacity(0.14)
    }

    // MARK: - Notch Background (Image 2 for Light Mode, Dark Shade of Image 2 for Dark Mode)
    @ViewBuilder
    private var notchBackground: some View {
        let bottomRadius: CGFloat = isExpanded ? 24 : 14
        let topRadius: CGFloat = hasHardwareNotch ? 0 : bottomRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )

        GeometryReader { geo in
            ZStack {
                if let nsImg = notchBackgroundImage {
                    Image(nsImage: nsImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay {
                            if isDarkMode {
                                // Dark shade of Image 2: obsidian veil over the warm radial vignette
                                Color.black.opacity(0.85)
                            } else {
                                // Light mode: pristine warm cream Image 2 with subtle gentle softening
                                Color.white.opacity(0.06)
                            }
                        }
                } else {
                    if isDarkMode {
                        Color.black
                    } else {
                        Color(red: 0.96, green: 0.94, blue: 0.91)
                    }
                }
            }
            .clipShape(shape)
        }
    }

    // MARK: - Primary Notch Bar (Collapsed State: Video Frame 0)
    // Left: "English Listening" | Center: Connecting Stardust Beam | Right: "Japanese 聞き取り中"
    private var primaryNotchBar: some View {
        HStack(alignment: .center, spacing: 12) {
            // Left: Input language & Listening status (White)
            VStack(alignment: .leading, spacing: 1) {
                Text(detectedOrInputLanguageName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(secondaryInputTextColor)

                Text(transcriptionManager.currentTranscript.isEmpty ? "Listening" : transcriptionManager.currentTranscript)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(primaryInputTextColor)
                    .lineLimit(1)
            }
            .frame(minWidth: 70, alignment: .leading)

            // Center: Connecting fluid particle wave beam
            DynamicNotchConnectingBeamView(
                audioLevel: transcriptionManager.audioLevel,
                isSpeaking: transcriptionManager.isSpeaking,
                height: 24,
                isDarkMode: isDarkMode
            )
            .frame(maxWidth: .infinity)

            // Right: Translated language & Status (Warm White 3000K in Dark Mode, Deep Cognac in Light Mode)
            VStack(alignment: .trailing, spacing: 1) {
                Text(currentTargetLanguageDisplayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(secondaryTranslatedTextColor)

                Text(primaryNotchRightStatusText)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(primaryTranslatedTextColor)
                    .lineLimit(1)
            }
            .frame(minWidth: 70, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    // MARK: - Focused Translation View (Expanded State: Video Frame 3 & 4)
    private var focusedTranslationView: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 1. Sleek Controls Bar: Audio Sources (MIC, SYS, BOTH) on Top Left & Target Dropdown Box on Top Right
            HStack(spacing: 8) {
                audioSourceToggleBar

                Spacer()

                quickActionControls

                targetLanguageSelectionPill
            }
            .padding(.bottom, 2)

            if showLanguagePicker {
                quickLanguageDropdownView
            }

            // 2. Camera Voice Command Marquee displayed directly below Mac camera (offset +5dp)
            HStack {
                Spacer()
                CameraVoiceCommandMarqueeView(
                    transcriptionManager: transcriptionManager,
                    isDarkMode: isDarkMode
                )
                .offset(y: 5)
                Spacer()
            }
            .padding(.top, -4)
            .padding(.bottom, -6)

            // 3. Input Section: Language Label & High-Contrast Bold Text
            VStack(alignment: .leading, spacing: 4) {
                Text(detectedOrInputLanguageName)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(secondaryInputTextColor)

                if !transcriptionManager.currentTranscript.isEmpty {
                    FluidTypingTextView(
                        text: transcriptionManager.currentTranscript,
                        isSpeaking: transcriptionManager.isSpeaking,
                        isItalic: false,
                        baseFontSize: 19,
                        enlargedFontSize: 22.5,
                        primaryColor: primaryInputTextColor,
                        isDarkMode: isDarkMode
                    )
                } else {
                    Text("Listening to incoming speech...")
                        .font(.system(size: 16.5, weight: .regular))
                        .foregroundStyle(secondaryInputTextColor.opacity(0.60))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            // 3. Dynamic Translating Particle Spray Waveform (Seen in Pin video during active speech & translation)
            DynamicNotchConnectingBeamView(
                audioLevel: transcriptionManager.audioLevel,
                isSpeaking: transcriptionManager.isSpeaking,
                height: 28,
                isDarkMode: isDarkMode
            )
            .padding(.vertical, 2)

            // 4. Output Section: Target Language Label & Italic Text + Circular Play Button
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(currentTargetLanguageDisplayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(secondaryTranslatedTextColor)

                    let effectiveInput = transcriptionManager.detectedLanguageCode ?? settings.selectedLanguageCode
                    let isSameLang = settings.isSameAsTarget(inputCode: effectiveInput, targetCode: settings.targetLanguageCode)
                    let hasValidTranslation = !transcriptionManager.translatedTranscript.isEmpty && transcriptionManager.translatedTranscript.caseInsensitiveCompare(transcriptionManager.currentTranscript) != .orderedSame && !isSameLang

                    if hasValidTranslation {
                        FluidTypingTextView(
                            text: transcriptionManager.translatedTranscript,
                            isSpeaking: transcriptionManager.isSpeaking || speechPlayer.isSpeaking,
                            isItalic: true,
                            baseFontSize: 19,
                            enlargedFontSize: 22.5,
                            primaryColor: primaryTranslatedTextColor,
                            isDarkMode: isDarkMode
                        )
                    } else if isSameLang {
                        Text("Same as input language (no translation needed)")
                            .font(.system(size: 15, weight: .medium).italic())
                            .foregroundStyle(secondaryTranslatedTextColor.opacity(0.50))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(settings.isTranslating ? targetListeningStatus : "Transcribing live in notch...")
                            .font(.system(size: 16.5, weight: .regular).italic())
                            .foregroundStyle(secondaryTranslatedTextColor.opacity(0.60))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Spacer(minLength: 4)

                // Circular Play / Pause Speaker Button
                Button {
                    let effectiveInput = transcriptionManager.detectedLanguageCode ?? settings.selectedLanguageCode
                    let isSameLang = settings.isSameAsTarget(inputCode: effectiveInput, targetCode: settings.targetLanguageCode)
                    let hasValidTranslation = !transcriptionManager.translatedTranscript.isEmpty && transcriptionManager.translatedTranscript.caseInsensitiveCompare(transcriptionManager.currentTranscript) != .orderedSame && !isSameLang
                    let textToPlay = hasValidTranslation ? transcriptionManager.translatedTranscript : transcriptionManager.currentTranscript
                    speechPlayer.togglePlayback(text: textToPlay, languageCode: settings.targetLanguageCode)
                } label: {
                    ZStack {
                        Circle()
                            .fill(isDarkMode ? LiveScriptTheme.Colors.warmWhite3000KDark : Color(red: 0.88, green: 0.80, blue: 0.70))
                            .frame(width: 36, height: 36)

                        Image(systemName: speechPlayer.isSpeaking ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(primaryTranslatedTextColor)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Audio Options (MIC, SYSTEM, BOTH with Warm White Selection & No Outer Pill)
    private var audioSourceToggleBar: some View {
        HStack(spacing: 5) {
            ForEach([
                (AudioInputSource.microphone, "MIC"),
                (AudioInputSource.systemAudio, "SYSTEM"),
                (AudioInputSource.combined, "BOTH")
            ], id: \.0) { source, label in
                let isSelected = (audioCaptureManager.activeSource == source)

                Button {
                    audioCaptureManager.startCapture(source: source)
                } label: {
                    Text(label)
                        .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? primaryTranslatedTextColor : secondaryInputTextColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            isSelected ? (isDarkMode ? LiveScriptTheme.Colors.warmWhite3000K.opacity(0.18) : Color(red: 0.42, green: 0.25, blue: 0.10).opacity(0.12)) : pillBackground
                        )
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? primaryTranslatedTextColor.opacity(0.40) : Color.clear, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Quick Action Controls (Clear & Pause/Continue Buttons)
    private var quickActionControls: some View {
        HStack(spacing: 5) {
            Button {
                transcriptionManager.clearCurrentScreen()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 8.5, weight: .bold))
                    Text("Clear")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(secondaryInputTextColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 4.5)
                .background(pillBackground)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                if transcriptionManager.isPaused {
                    transcriptionManager.resumeTranslation()
                } else {
                    transcriptionManager.pauseTranslation()
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: transcriptionManager.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(transcriptionManager.isPaused ? "Continue" : "Pause")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .foregroundStyle(transcriptionManager.isPaused ? Color.white : secondaryInputTextColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(
                    transcriptionManager.isPaused
                        ? LiveScriptTheme.Colors.translationSapphire
                        : pillBackground
                )
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Target Translation Language Dropdown Pill (Top Right)
    private var targetLanguageSelectionPill: some View {
        Button {
            withAnimation(LiveScriptTheme.AnimationSprings.snappy) {
                showLanguagePicker.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Text(settings.isTranslating ? "\(currentTargetLanguageFlag) \(currentTargetLanguageDisplayName)" : "Original")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryTranslatedTextColor)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(secondaryTranslatedTextColor)
                    .rotationEffect(.degrees(showLanguagePicker ? 180 : 0))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(pillBackground)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var detectedOrInputLanguageName: String {
        if let detected = transcriptionManager.detectedLanguageName, !detected.isEmpty {
            return detected
        }
        if settings.selectedLanguageCode == "auto" {
            return "Auto-Detect"
        }
        if let match = Self.availableInputLanguages.first(where: { $0.code == settings.selectedLanguageCode }) {
            return match.name
        }
        let clean = settings.selectedLanguage.displayName.components(separatedBy: " (").first ?? settings.selectedLanguage.languageName
        return clean.isEmpty ? "Auto-Detect" : clean
    }

    private var currentInputLanguageFlag: String {
        if let detectedCode = transcriptionManager.detectedLanguageCode {
            if let match = Self.availableInputLanguages.first(where: { $0.code.hasPrefix(detectedCode) || $0.code == detectedCode }) {
                return match.flag
            }
        }
        if settings.selectedLanguageCode == "auto" {
            return "🌐"
        }
        if let match = Self.availableInputLanguages.first(where: { $0.code == settings.selectedLanguageCode }) {
            return match.flag
        }
        return settings.selectedLanguage.flag
    }

    private var currentTargetLanguageDisplayName: String {
        if let name = settings.targetLanguage?.displayName, !name.isEmpty {
            return name
        }
        if let match = Self.availableTargetLanguages.first(where: { $0.code == settings.targetLanguageCode }) {
            return match.name
        }
        return "Japanese"
    }

    private var primaryNotchRightStatusText: String {
        let effectiveInput = transcriptionManager.detectedLanguageCode ?? settings.selectedLanguageCode
        let isSameLang = settings.isSameAsTarget(inputCode: effectiveInput, targetCode: settings.targetLanguageCode)
        if isSameLang {
            return "Same as Input"
        } else if !transcriptionManager.translatedTranscript.isEmpty && transcriptionManager.translatedTranscript.caseInsensitiveCompare(transcriptionManager.currentTranscript) != .orderedSame {
            return transcriptionManager.translatedTranscript
        } else {
            return targetListeningStatus
        }
    }

    private var currentTargetLanguageFlag: String {
        if let flag = settings.targetLanguage?.flag, !flag.isEmpty {
            return flag
        }
        if let match = Self.availableTargetLanguages.first(where: { $0.code == settings.targetLanguageCode }) {
            return match.flag
        }
        return "🇯🇵"
    }

    private var targetListeningStatus: String {
        let code = settings.targetLanguageCode.lowercased()
        if code.hasPrefix("ja") {
            return "聞き取り中"
        } else if code.hasPrefix("es") {
            return "Escuchando"
        } else if code.hasPrefix("fr") {
            return "Écoute"
        } else if code.hasPrefix("de") {
            return "Zuhören"
        } else if code.hasPrefix("zh") {
            return "聆听中"
        } else if code.hasPrefix("ko") {
            return "청취 중"
        } else if code.hasPrefix("hi") {
            return "सुन रहे हैं"
        } else if code.hasPrefix("it") {
            return "In ascolto"
        } else if code.hasPrefix("pt") {
            return "Ouvindo"
        } else if code.hasPrefix("ru") {
            return "Прослушивание"
        } else if code.hasPrefix("ar") {
            return "الاستماع"
        } else {
            return "Listening"
        }
    }

    private struct LangOption: Hashable {
        let code: String
        let flag: String
        let name: String
    }

    private static let availableInputLanguages: [LangOption] = [
        LangOption(code: "auto", flag: "🌐", name: "Auto-Detect"),
        LangOption(code: "en-US", flag: "🇺🇸", name: "English"),
        LangOption(code: "hi-IN", flag: "🇮🇳", name: "Hindi"),
        LangOption(code: "es-ES", flag: "🇪🇸", name: "Spanish"),
        LangOption(code: "fr-FR", flag: "🇫🇷", name: "French"),
        LangOption(code: "de-DE", flag: "🇩🇪", name: "German"),
        LangOption(code: "ja-JP", flag: "🇯🇵", name: "Japanese"),
        LangOption(code: "zh-CN", flag: "🇨🇳", name: "Chinese"),
        LangOption(code: "it-IT", flag: "🇮🇹", name: "Italian"),
        LangOption(code: "ko-KR", flag: "🇰🇷", name: "Korean"),
        LangOption(code: "pt-BR", flag: "🇧🇷", name: "Portuguese"),
        LangOption(code: "ru-RU", flag: "🇷🇺", name: "Russian"),
        LangOption(code: "ar-SA", flag: "🇸🇦", name: "Arabic")
    ]

    private static let availableTargetLanguages: [LangOption] = [
        LangOption(code: "ja", flag: "🇯🇵", name: "Japanese"),
        LangOption(code: "en", flag: "🇺🇸", name: "English"),
        LangOption(code: "hi", flag: "🇮🇳", name: "Hindi"),
        LangOption(code: "es", flag: "🇪🇸", name: "Spanish"),
        LangOption(code: "fr", flag: "🇫🇷", name: "French"),
        LangOption(code: "de", flag: "🇩🇪", name: "German"),
        LangOption(code: "zh", flag: "🇨🇳", name: "Chinese"),
        LangOption(code: "ko", flag: "🇰🇷", name: "Korean"),
        LangOption(code: "it", flag: "🇮🇹", name: "Italian"),
        LangOption(code: "pt", flag: "🇧🇷", name: "Portuguese"),
        LangOption(code: "ru", flag: "🇷🇺", name: "Russian"),
        LangOption(code: "ar", flag: "🇸🇦", name: "Arabic")
    ]

    // MARK: - Quick Target Language Dropdown (Greys out & disables same input language)
    private var quickLanguageDropdownView: some View {
        let effectiveInputCode = transcriptionManager.detectedLanguageCode ?? settings.selectedLanguageCode

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Self.availableTargetLanguages, id: \.code) { lang in
                    let isSameAsInput = settings.isSameAsTarget(inputCode: effectiveInputCode, targetCode: lang.code)
                    let isSelected: Bool = (settings.targetLanguageCode == lang.code && settings.isTranslating && !isSameAsInput)

                    Button {
                        guard !isSameAsInput else { return }
                        settings.targetLanguageCode = lang.code
                        transcriptionManager.updateTargetLanguage(to: lang.name, languageCode: lang.code)
                        withAnimation(LiveScriptTheme.AnimationSprings.snappy) {
                            showLanguagePicker = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(lang.flag)
                                .font(.system(size: 12))
                            Text(lang.name)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium, design: .rounded))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            isSameAsInput ? (isDarkMode ? Color.white.opacity(0.04) : Color.black.opacity(0.03)) :
                            (isSelected ? (isDarkMode ? LiveScriptTheme.Colors.warmWhite3000K.opacity(0.28) : Color(red: 0.42, green: 0.25, blue: 0.10).opacity(0.18)) : pillBackground)
                        )
                        .foregroundStyle(
                            isSameAsInput ? (isDarkMode ? Color.white.opacity(0.30) : Color.black.opacity(0.25)) :
                            (isSelected ? primaryTranslatedTextColor : primaryInputTextColor)
                        )
                        .clipShape(Capsule())
                        .opacity(isSameAsInput ? 0.35 : 1.0)
                    }
                    .disabled(isSameAsInput)
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 3)
        }
        .frame(height: 35)
    }
}

/// Elegant fading marquee ticker displaying voice command tips directly below the MacBook camera notch
public struct CameraVoiceCommandMarqueeView: View {
    @Bindable var transcriptionManager: TranscriptionManager
    let isDarkMode: Bool

    private struct VoiceTip: Identifiable {
        let id: Int
        let icon: String
        let prefix: String
        let command: String
        let suffix: String
    }

    private let tips: [VoiceTip] = [
        VoiceTip(id: 0, icon: "stop.circle.fill", prefix: "Say ", command: "“stop”", suffix: " to pause translation"),
        VoiceTip(id: 1, icon: "play.circle.fill", prefix: "Say ", command: "“continue”", suffix: " to resume translation"),
        VoiceTip(id: 2, icon: "arrow.counterclockwise.circle.fill", prefix: "Say ", command: "“clear”", suffix: " to reset screen"),
        VoiceTip(id: 3, icon: "power.circle.fill", prefix: "Say ", command: "“quit”", suffix: " to exit LiveScript")
    ]

    @State private var currentIndex: Int = 0
    @State private var timerTask: Task<Void, Never>? = nil

    public init(transcriptionManager: TranscriptionManager, isDarkMode: Bool) {
        self.transcriptionManager = transcriptionManager
        self.isDarkMode = isDarkMode
    }

    public var body: some View {
        ZStack {
            if let feedback = transcriptionManager.activeVoiceCommandFeedback {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(LiveScriptTheme.Colors.translationSapphire)
                    Text(feedback)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(LiveScriptTheme.Colors.translationSapphire)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(LiveScriptTheme.Colors.translationSapphire.opacity(isDarkMode ? 0.22 : 0.12))
                )
                .overlay(
                    Capsule()
                        .stroke(LiveScriptTheme.Colors.translationSapphire.opacity(0.40), lineWidth: 0.8)
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            } else if transcriptionManager.isPaused {
                HStack(spacing: 6) {
                    Button {
                        transcriptionManager.resumeTranslation()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("Continue")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(LiveScriptTheme.Colors.translationSapphire))
                    }
                    .buttonStyle(.plain)

                    Button {
                        transcriptionManager.clearCurrentScreen()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 9, weight: .semibold))
                            Text("Clear")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                        }
                        .foregroundStyle(isDarkMode ? Color.white.opacity(0.85) : Color.black.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            } else {
                let current = tips[currentIndex % tips.count]
                Button {
                    executeTip(current.id)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: current.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(isDarkMode ? LiveScriptTheme.Colors.translationSapphire : Color(red: 0.16, green: 0.52, blue: 0.87))

                        (
                            Text(current.prefix)
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            +
                            Text(current.command)
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            +
                            Text(current.suffix)
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        )
                        .foregroundStyle(isDarkMode ? Color.white.opacity(0.85) : Color.black.opacity(0.75))
                    }
                    .id(currentIndex)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(isDarkMode ? Color.white.opacity(0.06) : Color.black.opacity(0.05))
                    )
                    .overlay(
                        Capsule()
                            .stroke(isDarkMode ? Color.white.opacity(0.10) : Color.black.opacity(0.08), lineWidth: 0.7)
                    )
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeInOut(duration: 0.6), value: currentIndex)
        .animation(.easeInOut(duration: 0.3), value: transcriptionManager.activeVoiceCommandFeedback)
        .animation(.easeInOut(duration: 0.3), value: transcriptionManager.isPaused)
        .onAppear {
            startTimer()
        }
        .onDisappear {
            timerTask?.cancel()
            timerTask = nil
        }
    }

    private func executeTip(_ id: Int) {
        switch id {
        case 0:
            transcriptionManager.pauseTranslation()
        case 1:
            transcriptionManager.resumeTranslation()
        case 2:
            transcriptionManager.clearCurrentScreen()
        case 3:
            NSApplication.shared.terminate(nil)
        default:
            break
        }
    }

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_800_000_000)
                guard !Task.isCancelled else { break }
                withAnimation(.easeInOut(duration: 0.6)) {
                    currentIndex = (currentIndex + 1) % tips.count
                }
            }
        }
    }
}

/// PreferenceKey to report the active drawn shape rect back to AppKit NSPanel for click-through hit-testing
private struct NotchFramePreferenceKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

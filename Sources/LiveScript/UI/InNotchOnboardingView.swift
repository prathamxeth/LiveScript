import SwiftUI
import AppKit

/// In-Notch Professional Onboarding Experience
/// Styled to match the sleek OLED video aesthetic with pure black background,
/// pure white typography, and soft cyan translation accents.
public struct InNotchOnboardingView: View {
    public var onComplete: () -> Void

    @State private var currentStep: Int = 0
    @Bindable private var settings = AppSettings.shared
    @State private var apiKeyInput: String = ""
    @State private var showKeyPlaintext: Bool = false

    public init(onComplete: @escaping () -> Void) {
        self.onComplete = onComplete
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Centered Magic Sphere - Compact & elegant
            MagicSphereView(
                size: 32,
                audioLevel: 0.08,
                isSpeaking: true,
                isPaused: false
            )
            .padding(.top, 2)

            // Step Content
            ZStack {
                if currentStep == 0 {
                    step0GreetingView
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                } else if currentStep == 1 {
                    step1MeetPartnerView
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                } else {
                    step2BYOKView
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
            }
            .animation(LiveScriptTheme.AnimationSprings.fluidIsland, value: currentStep)

            // Step Indicator Dots in Celestial Sapphire
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == currentStep ? LiveScriptTheme.Colors.translationSapphire : Color.white.opacity(0.18))
                        .frame(width: index == currentStep ? 14 : 4, height: 3)
                        .animation(LiveScriptTheme.AnimationSprings.snappy, value: currentStep)
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .onAppear {
            apiKeyInput = settings.geminiAPIKey
        }
    }

    // MARK: - Step 0: "Hi, how are you today?"
    private var step0GreetingView: some View {
        VStack(spacing: 6) {
            Text("Hi, how are you today?")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)

            Text("Your real-time translation partner in the Mac notch.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .multilineTextAlignment(.center)

            Spacer().frame(height: 2)

            Button {
                withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                    currentStep = 1
                }
            } label: {
                HStack(spacing: 6) {
                    Text("Begin")
                        .font(.system(size: 11.5, weight: .bold))
                    Text("➔")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(Color.black)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(LiveScriptTheme.Colors.translationSapphire)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Step 1: "Meet LiveScript"
    private var step1MeetPartnerView: some View {
        VStack(spacing: 6) {
            Text("Meet LiveScript")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)

            Text("I am your translation partner in your notch.\nPing me anytime to translate in real time.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .multilineTextAlignment(.center)
                .lineSpacing(2)

            Spacer().frame(height: 2)

            HStack(spacing: 12) {
                Button {
                    withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                        currentStep = 0
                    }
                } label: {
                    Text("Back")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.50))
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                        currentStep = 2
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Next")
                            .font(.system(size: 11.5, weight: .bold))
                        Text("➔")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(LiveScriptTheme.Colors.translationSapphire)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Step 2: "Bring Your Own Key"
    private var step2BYOKView: some View {
        VStack(spacing: 6) {
            Text("Bring Your Own Key (BYOK)")
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)

            Text("Enter your Google Gemini key or use the included engine.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .multilineTextAlignment(.center)

            // Sleek In-Notch API Key Field
            HStack(spacing: 6) {
                Image(systemName: "key.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(LiveScriptTheme.Colors.translationSapphire)

                if showKeyPlaintext {
                    TextField("Gemini API Key (AIzaSy...)", text: $apiKeyInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.white)
                } else {
                    SecureField("Gemini API Key (AIzaSy...)", text: $apiKeyInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.white)
                }

                Button {
                    showKeyPlaintext.toggle()
                } label: {
                    Image(systemName: showKeyPlaintext ? "eye.slash" : "eye")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.50))
                }
                .buttonStyle(.plain)

                Button {
                    if let string = NSPasteboard.general.string(forType: .string) {
                        apiKeyInput = string.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Text("Paste")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(LiveScriptTheme.Colors.translationSapphire)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            HStack(spacing: 12) {
                Button {
                    withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                        currentStep = 1
                    }
                } label: {
                    Text("Back")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.50))
                }
                .buttonStyle(.plain)

                Button {
                    saveAndFinish()
                } label: {
                    HStack(spacing: 5) {
                        Text("Start Translating")
                            .font(.system(size: 11.5, weight: .bold))
                        Text("✨")
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(LiveScriptTheme.Colors.translationSapphire)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func saveAndFinish() {
        let cleanKey = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanKey.isEmpty {
            settings.geminiAPIKey = cleanKey
        }
        settings.hasCompletedOnboarding = true
        onComplete()
    }
}

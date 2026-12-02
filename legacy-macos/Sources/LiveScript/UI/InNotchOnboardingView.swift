import SwiftUI
import AppKit

/// In-Notch Professional Onboarding Experience
/// Styled to match the sleek OLED video aesthetic with pure black background,
/// pure white typography, and soft cyan translation accents.
public struct InNotchOnboardingView: View {
    public var onComplete: () -> Void

    @State private var currentStep: Int = 0
    @Bindable private var settings = AppSettings.shared
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }
    private var primaryTextColor: Color { isDark ? .white : Color(red: 0.10, green: 0.11, blue: 0.14) }
    private var secondaryTextColor: Color { isDark ? .white.opacity(0.72) : Color(red: 0.32, green: 0.34, blue: 0.38) }
    private var tertiaryTextColor: Color { isDark ? .white.opacity(0.50) : Color(red: 0.45, green: 0.47, blue: 0.52) }
    private var dotInactiveColor: Color { isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.18) }

    public init(onComplete: @escaping () -> Void) {
        self.onComplete = onComplete
    }

    public var body: some View {
        VStack(spacing: 10) {
            // Centered Magic Sphere - Prominent, floating cleanly below the notch
            MagicSphereView(
                size: 38,
                audioLevel: 0.12,
                isSpeaking: true,
                isPaused: false
            )
            .padding(.top, 6)
            .padding(.bottom, 2)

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
                    step2ReadyView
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
                        .fill(index == currentStep ? LiveScriptTheme.Colors.translationSapphire : dotInactiveColor)
                        .frame(width: index == currentStep ? 14 : 4, height: 3)
                        .animation(LiveScriptTheme.AnimationSprings.snappy, value: currentStep)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Step 0: "Hi, how are you today?"
    private var step0GreetingView: some View {
        VStack(spacing: 6) {
            Text("Hi, how are you today?")
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(primaryTextColor)
                .multilineTextAlignment(.center)

            Text("Your real-time translation partner in the Mac notch.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(secondaryTextColor)
                .multilineTextAlignment(.center)

            Spacer().frame(height: 4)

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
                .padding(.horizontal, 18)
                .padding(.vertical, 6.5)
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
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(primaryTextColor)
                .multilineTextAlignment(.center)

            Text("I am your translation partner in your notch.\nPing me anytime to translate in real time.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(secondaryTextColor)
                .multilineTextAlignment(.center)
                .lineSpacing(2)

            Spacer().frame(height: 4)

            HStack(spacing: 14) {
                Button {
                    withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                        currentStep = 0
                    }
                } label: {
                    Text("Back")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(tertiaryTextColor)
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
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6.5)
                    .background(LiveScriptTheme.Colors.translationSapphire)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Step 2: "Ready to Translate?" (Clean & Minimal)
    private var step2ReadyView: some View {
        VStack(spacing: 8) {
            Text("Ready to Translate?")
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(primaryTextColor)
                .multilineTextAlignment(.center)

            Spacer().frame(height: 4)

            HStack(spacing: 14) {
                Button {
                    withAnimation(LiveScriptTheme.AnimationSprings.fluidIsland) {
                        currentStep = 1
                    }
                } label: {
                    Text("Back")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(tertiaryTextColor)
                }
                .buttonStyle(.plain)

                Button {
                    saveAndFinish()
                } label: {
                    HStack(spacing: 6) {
                        Text("Start Translating")
                            .font(.system(size: 12, weight: .bold))
                        Text("✨")
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(LiveScriptTheme.Colors.translationSapphire)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func saveAndFinish() {
        settings.hasCompletedOnboarding = true
        onComplete()
    }
}

import SwiftUI

/// Translating Sequence Pill Component (Pin 2 Reference: https://pin.it/729JeVMc5)
/// An oval/capsule shaped element with the signature purple-to-orange gradient background,
/// crisp high-contrast typography, animated gradient shimmer, and glowing aura.
public struct TranslatingSequencePill: View {
    public var title: String
    public var icon: String?
    public var isAnimated: Bool
    public var showWaveDots: Bool
    public var height: CGFloat

    @State private var gradientOffset: CGFloat = -1.0
    @State private var dotPulse: Bool = false

    public init(
        title: String,
        icon: String? = nil,
        isAnimated: Bool = true,
        showWaveDots: Bool = true,
        height: CGFloat = 32
    ) {
        self.title = title
        self.icon = icon
        self.isAnimated = isAnimated
        self.showWaveDots = showWaveDots
        self.height = height
    }

    public var body: some View {
        HStack(spacing: 6.5) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: height * 0.38, weight: .bold))
                    .foregroundStyle(Color.white)
            }

            if showWaveDots {
                // Animated 3-dot thinking/translating sequence
                HStack(spacing: 3) {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 3.5, height: 3.5)
                        .scaleEffect(dotPulse ? 1.3 : 0.75)
                        .opacity(dotPulse ? 1.0 : 0.5)
                        .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: dotPulse)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 3.5, height: 3.5)
                        .scaleEffect(dotPulse ? 0.75 : 1.3)
                        .opacity(dotPulse ? 0.5 : 1.0)
                        .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true).delay(0.18), value: dotPulse)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 3.5, height: 3.5)
                        .scaleEffect(dotPulse ? 1.2 : 0.75)
                        .opacity(dotPulse ? 0.9 : 0.4)
                        .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true).delay(0.36), value: dotPulse)
                }
            }

            Text(title)
                .font(.system(size: height * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .lineLimit(1)
        }
        .padding(.horizontal, height * 0.45)
        .frame(height: height)
        .background(
            ZStack {
                // Signature Purple-to-Orange gradient background
                LiveScriptTheme.Gradients.translatingPill

                // Shimmering specular highlight sweep
                if isAnimated {
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color.white.opacity(0.35),
                            Color.clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .rotationEffect(.degrees(20))
                    .offset(x: gradientOffset * 80)
                }
            }
        )
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.70),
                            Color.white.opacity(0.15),
                            Color.white.opacity(0.40)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
        )
        .shadow(
            color: LiveScriptTheme.Colors.pillCoral.opacity(0.55),
            radius: 8,
            x: 0,
            y: 3
        )
        .onAppear {
            if isAnimated {
                withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false)) {
                    gradientOffset = 1.0
                }
            }
            if showWaveDots {
                dotPulse = true
            }
        }
    }
}

/// Interactive Pill Button styled with the Translating Sequence gradient (Used for Begin, Next, BYOK actions)
public struct TranslatingSequenceButton: View {
    public var title: String
    public var icon: String?
    public var height: CGFloat
    public var isPrimary: Bool
    public var action: () -> Void

    @State private var isHovered: Bool = false

    public init(
        title: String,
        icon: String? = nil,
        height: CGFloat = 34,
        isPrimary: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.height = height
        self.isPrimary = isPrimary
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: height * 0.36, weight: .bold))
                }

                Text(title)
                    .font(.system(size: height * 0.38, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, height * 0.6)
            .frame(height: height)
            .background(
                Group {
                    if isPrimary {
                        LiveScriptTheme.Gradients.translatingPill
                    } else {
                        LiveScriptTheme.Colors.surfaceGlassHighlight
                    }
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHovered ? 0.85 : 0.50),
                                Color.white.opacity(0.15),
                                Color.white.opacity(isHovered ? 0.60 : 0.30)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
            )
            .shadow(
                color: isPrimary ? LiveScriptTheme.Colors.pillCoral.opacity(isHovered ? 0.70 : 0.45) : Color.clear,
                radius: isHovered ? 12 : 7,
                x: 0,
                y: isHovered ? 4 : 2
            )
            .scaleEffect(isHovered ? 1.03 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(LiveScriptTheme.AnimationSprings.snappy) {
                isHovered = hovering
            }
        }
    }
}

/// Language Option Pill Component (Pin 3 Reference: https://pin.it/7xQFyfN3o)
/// An interactive capsule chip for language conversion pairs, glowing when active.
public struct LanguageOptionPillView: View {
    public var flag: String
    public var title: String
    public var subtitle: String?
    public var isSelected: Bool
    public var action: () -> Void

    @State private var isHovered: Bool = false

    public init(
        flag: String,
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.flag = flag
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if !flag.isEmpty {
                    Text(flag)
                        .font(.system(size: 11))
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 10, weight: isSelected ? .bold : .semibold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 7.5, weight: .regular, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.70))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Group {
                    if isSelected {
                        LiveScriptTheme.Gradients.translatingPill
                    } else if isHovered {
                        LiveScriptTheme.Colors.surfaceGlassHighlight
                    } else {
                        LiveScriptTheme.Colors.surfaceGlass
                    }
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected
                            ? LinearGradient(
                                colors: [Color.white.opacity(0.8), LiveScriptTheme.Colors.pillCoral.opacity(0.8)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(isHovered ? 0.35 : 0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                        lineWidth: isSelected ? 1.0 : 0.6
                    )
            )
            .shadow(
                color: isSelected ? LiveScriptTheme.Colors.pillCoral.opacity(0.50) : Color.clear,
                radius: 6,
                x: 0,
                y: 2
            )
            .scaleEffect(isHovered ? 1.03 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(LiveScriptTheme.AnimationSprings.snappy) {
                isHovered = hovering
            }
        }
    }
}

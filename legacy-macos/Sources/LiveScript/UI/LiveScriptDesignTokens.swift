import SwiftUI

/// Ultra-modern design tokens, animated gradients, and interactive components for LiveScript.
/// Crafted to match the AI Agent conversational aesthetics, Magic Sphere logo, Translating Sequence Pill,
/// colorful animated typography, and high-precision neon outline border.
public enum LiveScriptTheme {
    // MARK: - Color Palette & Semantic Tokens
    public enum Colors {
        /// Deep obsidian true-black OLED background
        public static let surfaceObsidian = Color(red: 0.030, green: 0.032, blue: 0.042)
        /// Concentric inner core card surface
        public static let surfaceCore = Color(red: 0.052, green: 0.056, blue: 0.074)
        /// Translucent glass surface layer
        public static let surfaceGlass = Color.white.opacity(0.065)
        /// Highlight glass for interactive hover/selected states
        public static let surfaceGlassHighlight = Color.white.opacity(0.15)
        /// Deep contrast reading card surface
        public static let surfaceCardDark = Color(red: 0.040, green: 0.044, blue: 0.058)

        // Vibrant Neon & Iridescent Accents
        public static let emeraldLive = Color(red: 0.05, green: 0.98, blue: 0.65)
        public static let cyanNeon = Color(red: 0.0, green: 0.90, blue: 1.0)
        public static let violetGlow = Color(red: 0.65, green: 0.28, blue: 1.0)
        public static let magentaNeon = Color(red: 1.0, green: 0.22, blue: 0.75)
        public static let coralNeon = Color(red: 1.0, green: 0.38, blue: 0.22)
        public static let amberWarm = Color(red: 1.0, green: 0.65, blue: 0.15)
        public static let amberPaused = Color(red: 1.0, green: 0.68, blue: 0.15)

        // Video Pin Dynamic Island Signature Colors
        public static let translationCyan = Color(red: 0.38, green: 0.77, blue: 0.86)
        public static let translationCyanDark = Color(red: 0.11, green: 0.24, blue: 0.28)

        // Non-Apple Distinctive Translation Palette: Pure Diamond White & Radiant Electric Amethyst
        public static let translationAmethyst = Color(red: 0.76, green: 0.52, blue: 0.99)
        public static let translationAmethystDark = Color(red: 0.20, green: 0.11, blue: 0.35)
        public static let translationAmethystGlow = Color(red: 0.68, green: 0.38, blue: 0.96)

        // Celestial Breathe Aura Palette (From user image): Pure Diamond White & 2nd Dark Shade of Blue (Celestial Cobalt / Royal Sapphire)
        public static let translationSapphire = Color(red: 0.16, green: 0.53, blue: 0.95) // #2886DE / #1A5FC6
        public static let translationSapphireDark = Color(red: 0.08, green: 0.15, blue: 0.32) // #142652 - deep inner disc
        public static let translationSapphireGlow = Color(red: 0.22, green: 0.58, blue: 1.0)

        // 3000K Warm White Palette (Kelvin Incandescent Spectrum: #FFE7CC / #FFE2C2)
        public static let warmWhite3000K = Color(red: 1.0, green: 0.91, blue: 0.815) // Pure 3000K Warm White
        public static let warmWhite3000KSoft = Color(red: 1.0, green: 0.91, blue: 0.815).opacity(0.82)
        public static let warmWhite3000KDim = Color(red: 1.0, green: 0.91, blue: 0.815).opacity(0.45)
        public static let warmWhite3000KDark = Color(red: 0.28, green: 0.22, blue: 0.16) // Subtle warm disc backing

        // Translating Sequence Pill Signature Colors (Pin 2)
        public static let pillPurple = Color(red: 0.52, green: 0.14, blue: 0.92)
        public static let pillMagenta = Color(red: 0.85, green: 0.18, blue: 0.62)
        public static let pillCoral = Color(red: 0.98, green: 0.38, blue: 0.20)
        public static let pillAmber = Color(red: 1.0, green: 0.58, blue: 0.12)

        // Text Hierarchy
        public static let textPrimary = Color.white
        public static let textSecondary = Color.white.opacity(0.80)
        public static let textTertiary = Color.white.opacity(0.48)
        public static let textQuaternary = Color.white.opacity(0.24)
    }

    // MARK: - Vibrant Gradients & Shaders
    public enum Gradients {
        /// Translating Sequence Pill Gradient (Pin 2: Purple-to-Orange gradient transition)
        public static let translatingPill = LinearGradient(
            colors: [
                Colors.pillPurple,
                Colors.pillMagenta,
                Colors.pillCoral,
                Colors.pillAmber
            ],
            startPoint: .leading,
            endPoint: .trailing
        )

        /// Shimmer variant of Translating Pill for active thinking / pulsing states
        public static let translatingPillShimmer = LinearGradient(
            colors: [
                Colors.pillPurple,
                Colors.magentaNeon,
                Colors.pillCoral,
                Color.white.opacity(0.9),
                Colors.pillAmber,
                Colors.pillPurple
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Magic Sphere Holographic Plasma Gradient in App Signature Palette
        /// (Celestial Sapphire, Ice Cyan, Pure Diamond White, Warm White 3000K)
        public static let magicSpherePlasma = AngularGradient(
            colors: [
                Colors.translationSapphire,
                Colors.cyanNeon,
                Color.white,
                Colors.translationSapphireGlow,
                Colors.warmWhite3000K,
                Colors.translationCyan,
                Colors.translationSapphire
            ],
            center: .center
        )

        /// Outline Border Gradient (Pin 5: Glowing neon outline tracing the notch)
        public static let outlineBorder = LinearGradient(
            colors: [
                Colors.violetGlow.opacity(0.85),
                Colors.cyanNeon.opacity(0.75),
                Color.white.opacity(0.40),
                Colors.coralNeon.opacity(0.80),
                Colors.magentaNeon.opacity(0.85)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Subtle inner specular glass rim
        public static let innerGlassRim = LinearGradient(
            colors: [
                Color.white.opacity(0.35),
                Color.white.opacity(0.08),
                Color.white.opacity(0.18)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Colorful Animated Text Gradient (Pin 4)
        public static let colorfulTextGradient = LinearGradient(
            colors: [
                Color.white,
                Colors.cyanNeon,
                Colors.magentaNeon,
                Colors.amberWarm
            ],
            startPoint: .leading,
            endPoint: .trailing
        )

        /// Iridescent active spectrum gradient
        public static let iridescentSpectrum = LinearGradient(
            colors: [
                Colors.violetGlow,
                Colors.cyanNeon,
                Colors.emeraldLive
            ],
            startPoint: .leading,
            endPoint: .trailing
        )

        /// Equalizer audio bar gradient
        public static let audioBarGradient = LinearGradient(
            colors: [
                Colors.emeraldLive,
                Colors.cyanNeon
            ],
            startPoint: .bottom,
            endPoint: .top
        )

        /// Ambient background glow aura
        public static let ambientAura = RadialGradient(
            colors: [
                Colors.violetGlow.opacity(0.18),
                Colors.cyanNeon.opacity(0.12),
                Colors.pillCoral.opacity(0.08),
                Color.clear
            ],
            center: .top,
            startRadius: 20,
            endRadius: 240
        )
    }

    // MARK: - Physics & Springs
    public enum AnimationSprings {
        /// Apple Dynamic Island fluid morphing spring
        public static let fluidIsland: Animation = .spring(response: 0.36, dampingFraction: 0.74)
        /// Snappy responsive interaction for buttons & chips
        public static let snappy: Animation = .spring(response: 0.22, dampingFraction: 0.82)
        /// Smooth audio equalizer bounce
        public static let audioEqualizer: Animation = .interactiveSpring(response: 0.08, dampingFraction: 0.55)
    }

    // MARK: - Typography (Helvetica Rounded for Input, Coolvetica Rounded for Translated Output)
    public enum Typography {
        /// Helvetica Rounded for Spoken Input Text
        public static func inputFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
            if NSFont(name: "Helvetica-Rounded", size: size) != nil {
                return .custom("Helvetica-Rounded", size: size)
            } else if NSFont(name: "HelveticaRounded-Bold", size: size) != nil {
                return .custom("HelveticaRounded-Bold", size: size)
            } else if NSFont(name: "ArialRoundedMTBold", size: size) != nil {
                return .custom("ArialRoundedMTBold", size: size)
            } else {
                return .system(size: size, weight: weight, design: .rounded)
            }
        }

        /// Coolvetica Rounded for Translated Output Text
        public static func translatedFont(size: CGFloat, weight: Font.Weight = .bold, isItalic: Bool = true) -> Font {
            if NSFont(name: "CoolveticaRg-Regular", size: size) != nil {
                let base = Font.custom("CoolveticaRg-Regular", size: size)
                return isItalic ? base.italic() : base
            } else if NSFont(name: "Coolvetica", size: size) != nil {
                let base = Font.custom("Coolvetica", size: size)
                return isItalic ? base.italic() : base
            } else {
                let base = Font.system(size: size, weight: weight, design: .rounded)
                return isItalic ? base.italic() : base
            }
        }

        /// Automatic Font Registration for Bundled Fonts (Coolvetica)
        public static func registerCustomFonts() {
            let cwdFont = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Resources/Fonts/Coolvetica.ttf")
            let fontURLs = [
                Bundle.main.url(forResource: "Coolvetica", withExtension: "ttf", subdirectory: "Fonts"),
                Bundle.main.url(forResource: "Coolvetica", withExtension: "ttf"),
                FileManager.default.fileExists(atPath: cwdFont.path) ? cwdFont : nil
            ].compactMap { $0 }

            for url in fontURLs {
                var error: Unmanaged<CFError>?
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            }
        }
    }
}

/// Interactive Ripple / Press Button Style providing tactile haptic and visual response
public struct RippleButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat = 8
    public var accentGlow: Color = LiveScriptTheme.Colors.cyanNeon

    public init(cornerRadius: CGFloat = 8, accentGlow: Color = LiveScriptTheme.Colors.cyanNeon) {
        self.cornerRadius = cornerRadius
        self.accentGlow = accentGlow
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .shadow(color: accentGlow.opacity(configuration.isPressed ? 0.55 : 0.0), radius: 8)
            .animation(LiveScriptTheme.AnimationSprings.snappy, value: configuration.isPressed)
    }
}

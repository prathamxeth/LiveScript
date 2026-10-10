import SwiftUI

/// Magic Sphere AI Bot Interface Logo (Pin 1 Reference: https://pin.it/4U8ZXhsKZ)
/// A futuristic 3D holographic gradient sphere with liquid plasma rotation,
/// glass spherical specular reflection, breathing glow aura, and sound-reactive pulsation.
public struct MagicSphereView: View {
    public var size: CGFloat
    public var audioLevel: Float
    public var isSpeaking: Bool
    public var isPaused: Bool

    @State private var rotationAngle: Double = 0
    @State private var innerRotationAngle: Double = 0
    @State private var pulseScale: CGFloat = 1.0

    public init(
        size: CGFloat = 44,
        audioLevel: Float = 0.0,
        isSpeaking: Bool = false,
        isPaused: Bool = false
    ) {
        self.size = size
        self.audioLevel = audioLevel
        self.isSpeaking = isSpeaking
        self.isPaused = isPaused
    }

    public var body: some View {
        ZStack {
            // 1. Ambient Outer Radial Aura (Sound-reactive bloom)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            (isPaused ? LiveScriptTheme.Colors.amberPaused : LiveScriptTheme.Colors.translationSapphireGlow).opacity(0.45),
                            LiveScriptTheme.Colors.cyanNeon.opacity(0.30),
                            LiveScriptTheme.Colors.warmWhite3000K.opacity(0.18),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: size * 0.2,
                        endRadius: size * 0.85
                    )
                )
                .frame(width: size * 1.6, height: size * 1.6)
                .blur(radius: size * 0.22)
                .scaleEffect(effectiveAuraScale)

            // 2. Audio-reactive shockwave ring (when actively speaking)
            if isSpeaking || audioLevel > 0.05 {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [
                                LiveScriptTheme.Colors.cyanNeon.opacity(0.70),
                                LiveScriptTheme.Colors.translationSapphireGlow.opacity(0.50),
                                LiveScriptTheme.Colors.warmWhite3000K.opacity(0.30),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.2
                    )
                    .frame(width: size * 1.25, height: size * 1.25)
                    .scaleEffect(1.0 + CGFloat(audioLevel * 0.45))
                    .opacity(Double(max(0.2, min(1.0, audioLevel * 2.5))))
                    .animation(.easeOut(duration: 0.15), value: audioLevel)
            }

            // 3. Core Holographic Liquid Plasma Sphere
            ZStack {
                // Base dark body for 3D depth in deep midnight sapphire
                Circle()
                    .fill(Color(red: 0.04, green: 0.07, blue: 0.16))

                // Primary iridescent angular plasma in app's signature colors
                Circle()
                    .fill(LiveScriptTheme.Gradients.magicSpherePlasma)
                    .rotationEffect(.degrees(rotationAngle))
                    .opacity(isPaused ? 0.6 : 0.95)

                // Secondary counter-rotating fluid layer (creates swirling vortex inside the sphere)
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [
                                LiveScriptTheme.Colors.translationSapphire.opacity(0.85),
                                LiveScriptTheme.Colors.cyanNeon.opacity(0.80),
                                LiveScriptTheme.Colors.warmWhite3000K.opacity(0.75),
                                LiveScriptTheme.Colors.translationSapphireGlow.opacity(0.70),
                                LiveScriptTheme.Colors.translationSapphire.opacity(0.85)
                            ],
                            center: .center
                        )
                    )
                    .rotationEffect(.degrees(innerRotationAngle))
                    .blendMode(.screen)
                    .blur(radius: size * 0.12)

                // Concentric inner light nucleus
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.90),
                                LiveScriptTheme.Colors.cyanNeon.opacity(0.55),
                                LiveScriptTheme.Colors.translationSapphireGlow.opacity(0.30),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: size * 0.35
                        )
                    )
                    .frame(width: size * 0.6, height: size * 0.6)
                    .blur(radius: 2)

                // 4. Glass Sphere 3D Specular Highlight & Curvature (Glass Ball Look)
                // Top crescent reflection
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.85),
                                Color.white.opacity(0.18),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    .scaleEffect(x: 0.72, y: 0.45)
                    .offset(y: -size * 0.22)
                    .blur(radius: 1.0)

                // Bottom subtle bounce rim highlight
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.clear,
                                LiveScriptTheme.Colors.cyanNeon.opacity(0.40),
                                LiveScriptTheme.Colors.warmWhite3000K.opacity(0.70)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )

                // Outer Glass Bezel Ring
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.70),
                                LiveScriptTheme.Colors.translationSapphireGlow.opacity(0.45),
                                LiveScriptTheme.Colors.cyanNeon.opacity(0.35),
                                Color.white.opacity(0.20)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: max(0.8, size * 0.035)
                    )
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .shadow(
                color: LiveScriptTheme.Colors.translationSapphireGlow.opacity(0.50),
                radius: size * 0.35,
                x: 0,
                y: size * 0.08
            )
            .scaleEffect(effectiveCoreScale)
        }
        .frame(width: size, height: size)
        .onAppear {
            startPlasmaAnimations()
        }
    }

    private var effectiveCoreScale: CGFloat {
        let soundBounce = CGFloat(audioLevel * 0.28)
        return isSpeaking ? (1.0 + soundBounce) : pulseScale
    }

    private var effectiveAuraScale: CGFloat {
        let soundBounce = CGFloat(audioLevel * 0.40)
        return isSpeaking ? (1.08 + soundBounce) : pulseScale
    }

    private func startPlasmaAnimations() {
        // Continuous organic primary rotation
        withAnimation(.linear(duration: 8.0).repeatForever(autoreverses: false)) {
            rotationAngle = 360
        }
        // Counter rotation for internal fluid vortex
        withAnimation(.linear(duration: 12.0).repeatForever(autoreverses: false)) {
            innerRotationAngle = -360
        }
        // Subtle organic breathing scale
        withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
            pulseScale = 1.04
        }
    }
}

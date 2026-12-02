import SwiftUI

/// Particle Wave Fluid Animation (Pin 3wfU9NEFe: Dynamic Island Animated Interactions)
/// Features:
/// - Exact multi-frequency fluid sine wave ribbon with dual-pass neon glow bloom and translucent liquid fills.
/// - Integrated 9-bar Dynamic Island acoustic equalizer in the center with fluid harmonic motion.
/// - Floating luminous particle nodes (stardust beads) riding the crests with neon glow halos.
/// - Smooth audio-reactive amplitude scaling with living idle breathing tides.
/// - Continuous monotonous gradient color shift fading through iOS Dynamic Island sunset-violet-cyan palette.
public struct ParticleWaveFluidView: View {
    public var audioLevel: Float
    public var isSpeaking: Bool
    public var height: CGFloat

    @State private var colorShift: Double = 0.0

    public init(
        audioLevel: Float = 0.0,
        isSpeaking: Bool = false,
        height: CGFloat = 30
    ) {
        self.audioLevel = audioLevel
        self.isSpeaking = isSpeaking
        self.height = height
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let width = size.width
                let midY = size.height / 2.0
                let level = CGFloat(max(0.08, min(1.0, audioLevel * 2.8)))
                let currentAmp = isSpeaking ? (height * 0.44 * level) : (height * 0.16 + sin(time * 2.0) * 1.5)

                // 0. Soft Ambient Audio Glow in Center
                let glowWidth: CGFloat = min(width * 0.70, 240)
                let glowHeight: CGFloat = height * 0.95
                let glowRect = CGRect(x: (width - glowWidth) / 2.0, y: midY - glowHeight / 2.0, width: glowWidth, height: glowHeight)
                let ambientHue = colorShift.truncatingRemainder(dividingBy: 360.0) / 360.0
                let ambientColor = Color(hue: ambientHue, saturation: 0.85, brightness: 1.0)
                context.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [ambientColor.opacity(isSpeaking ? 0.22 : 0.08), ambientColor.opacity(0.0)]),
                        center: CGPoint(x: width / 2.0, y: midY),
                        startRadius: 2,
                        endRadius: glowWidth / 2.0
                    )
                )

                // 1. Multi-Harmonic Fluid Ribbon Waves
                // Two complementary liquid ribbon pairs creating filled depth
                let ribbon1Hue = (colorShift).truncatingRemainder(dividingBy: 360.0) / 360.0
                let ribbon2Hue = (colorShift + 65.0).truncatingRemainder(dividingBy: 360.0) / 360.0

                // Filled Fluid Underlay Ribbon
                var underPath = Path()
                underPath.move(to: CGPoint(x: 0, y: midY))
                for x in stride(from: 0.0, through: width, by: 3.0) {
                    let relX = x / width
                    let envelope = sin(relX * .pi)
                    let y = midY + sin(x * 0.022 + time * 2.6) * currentAmp * envelope
                    underPath.addLine(to: CGPoint(x: x, y: y))
                }
                for x in stride(from: width, through: 0.0, by: -3.0) {
                    let relX = x / width
                    let envelope = sin(relX * .pi)
                    let y = midY - sin(x * 0.018 - time * 2.0) * (currentAmp * 0.75) * envelope
                    underPath.addLine(to: CGPoint(x: x, y: y))
                }
                underPath.closeSubpath()

                let ribbonGradient = Gradient(colors: [
                    Color(hue: ribbon1Hue, saturation: 0.85, brightness: 1.0).opacity(0.16),
                    Color(hue: ribbon2Hue, saturation: 0.80, brightness: 0.95).opacity(0.24),
                    Color(hue: (ribbon1Hue + 0.3).truncatingRemainder(dividingBy: 1.0), saturation: 0.90, brightness: 1.0).opacity(0.12)
                ])
                context.fill(
                    underPath,
                    with: .linearGradient(ribbonGradient, startPoint: CGPoint(x: 0, y: midY), endPoint: CGPoint(x: width, y: midY))
                )

                // Fluid Wave Strands (Glow pass + Crisp Core pass + Iridescent highlight)
                let waveDefinitions: [(freq: Double, speed: Double, ampMul: CGFloat, opacity: Double, stroke: CGFloat, hueOff: Double)] = [
                    (freq: 0.016, speed: 2.1, ampMul: 0.80, opacity: 0.45, stroke: 1.8, hueOff: 0.0),
                    (freq: 0.025, speed: -2.7, ampMul: 1.00, opacity: 0.75, stroke: 2.2, hueOff: 45.0),
                    (freq: 0.034, speed: 3.6, ampMul: 1.15, opacity: 0.95, stroke: 2.6, hueOff: 90.0)
                ]

                for wave in waveDefinitions {
                    var path = Path()
                    let wavePhase = time * wave.speed
                    path.move(to: CGPoint(x: 0, y: midY))

                    for x in stride(from: 0.0, through: width, by: 2.0) {
                        let relX = x / width
                        let envelope = sin(relX * .pi)
                        let y = midY + sin(x * wave.freq + wavePhase) * (currentAmp * wave.ampMul) * envelope
                        path.addLine(to: CGPoint(x: x, y: y))
                    }

                    let strandGradient = Gradient(colors: [
                        Color(hue: (colorShift + wave.hueOff).truncatingRemainder(dividingBy: 360) / 360.0, saturation: 0.85, brightness: 1.0).opacity(wave.opacity),
                        Color(hue: (colorShift + wave.hueOff + 60).truncatingRemainder(dividingBy: 360) / 360.0, saturation: 0.80, brightness: 1.0).opacity(wave.opacity),
                        Color(hue: (colorShift + wave.hueOff + 120).truncatingRemainder(dividingBy: 360) / 360.0, saturation: 0.90, brightness: 0.95).opacity(wave.opacity)
                    ])

                    // 1a. Underglow Bloom
                    context.stroke(
                        path,
                        with: .linearGradient(strandGradient, startPoint: CGPoint(x: 0, y: midY), endPoint: CGPoint(x: width, y: midY)),
                        lineWidth: wave.stroke * 2.8
                    )

                    // 1b. Crisp Core Stroke
                    context.stroke(
                        path,
                        with: .linearGradient(strandGradient, startPoint: CGPoint(x: 0, y: midY), endPoint: CGPoint(x: width, y: midY)),
                        lineWidth: wave.stroke
                    )
                }

                // 2. Central Dynamic Island Sound Waveform Equalizer Bars (Pin 3wfU9NEFe)
                let barCount = 9
                let barWidth: CGFloat = 2.4
                let barSpacing: CGFloat = 3.4
                let totalBarWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * barSpacing
                let startBarX = (width - totalBarWidth) / 2.0

                // Harmonic bell-curve distribution centered at index 4
                let bellFactors: [CGFloat] = [0.40, 0.65, 0.95, 1.45, 1.95, 1.45, 0.95, 0.65, 0.40]

                for i in 0..<barCount {
                    let barX = startBarX + CGFloat(i) * (barWidth + barSpacing)
                    let bell = bellFactors[i]

                    // Independent sine oscillation phase for organic acoustic jumping
                    let phaseOsc = sin(time * 6.0 + Double(i) * 0.85) * 0.25 + 0.75
                    let barH = max(4.0, min(height * 0.92, (currentAmp * bell * CGFloat(phaseOsc) * 1.5) + 4.0))
                    let barRect = CGRect(x: barX, y: midY - barH / 2.0, width: barWidth, height: barH)

                    let barHue = (colorShift + Double(i * 14)).truncatingRemainder(dividingBy: 360) / 360.0
                    let barColor = Color(hue: barHue, saturation: 0.82, brightness: 1.0)

                    // Bar Glow
                    let barGlowRect = barRect.insetBy(dx: -1.5, dy: -1.5)
                    context.fill(Path(roundedRect: barGlowRect, cornerRadius: (barWidth + 3.0) / 2.0), with: .color(barColor.opacity(0.30)))

                    // Solid Bar
                    context.fill(Path(roundedRect: barRect, cornerRadius: barWidth / 2.0), with: .color(barColor.opacity(0.95)))
                }

                // 3. Floating Luminous Particle Nodes (Pin 3wfU9NEFe: Stardust riding the waves)
                let particleCount = 16
                for i in 0..<particleCount {
                    let fraction = Double(i) / Double(particleCount)
                    let speed = 32.0 + Double((i % 4) * 8)
                    let pX = fmod(width * fraction + (time * speed), width)
                    let envelope = sin((pX / width) * .pi)

                    // Match wave crest
                    let waveFreq = (i % 2 == 0) ? 0.025 : 0.016
                    let waveSpeed = (i % 2 == 0) ? -2.7 : 2.1
                    let pY = midY + sin(pX * waveFreq + time * waveSpeed) * currentAmp * envelope

                    let baseRadius: CGFloat = (i % 3 == 0 ? 2.6 : (i % 2 == 0 ? 2.0 : 1.6))
                    let pRadius = baseRadius * (isSpeaking ? 1.30 : 1.0)
                    let pRect = CGRect(x: pX - pRadius, y: pY - pRadius, width: pRadius * 2, height: pRadius * 2)

                    let pHue = (colorShift + Double(i * 22)).truncatingRemainder(dividingBy: 360) / 360.0
                    let pColor = Color(hue: pHue, saturation: 0.80, brightness: 1.0)

                    // Outer Halo Bloom
                    let haloRect = pRect.insetBy(dx: -3.0, dy: -3.0)
                    context.fill(Path(ellipseIn: haloRect), with: .color(pColor.opacity(0.28)))

                    // Core Luminous Bead
                    context.fill(Path(ellipseIn: pRect), with: .color(pColor.opacity(0.96)))
                }
            }
        }
        .frame(height: height)
        .onAppear {
            withAnimation(.linear(duration: 16.0).repeatForever(autoreverses: false)) {
                colorShift = 360.0
            }
        }
    }
}

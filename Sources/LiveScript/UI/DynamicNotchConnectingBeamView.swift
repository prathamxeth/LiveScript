import SwiftUI

/// Ultra-Smooth Fluid Dynamic Hydrodynamic Waveform Visualizer
/// Organic fluid aesthetics as seen in Apple Dynamic Island & Pin reference:
/// - Volumetric overlapping dual fluid ribbons with translucent liquid body fills
/// - Multi-frequency harmonic superposition creating organic counter-currents and fluid tides
/// - Broad expansive envelope (0.58 power) spreading liquid motion across the entire connector
/// - 72 floating liquid mist droplets and stardust motes dispersing dynamically in 3D-like suspension
/// - Zero harsh solid lines; soft anti-aliased fluid streamlines with luminous depth
/// - Dynamic adaptation between Light Mode (amber/slate) and Dark Mode (aqua/warm white 3000K)
public struct DynamicNotchConnectingBeamView: View {
    public var audioLevel: Float
    public var isSpeaking: Bool
    public var height: CGFloat
    public var isDarkMode: Bool

    public init(
        audioLevel: Float = 0.0,
        isSpeaking: Bool = false,
        height: CGFloat = 28,
        isDarkMode: Bool = true
    ) {
        self.audioLevel = audioLevel
        self.isSpeaking = isSpeaking
        self.height = height
        self.isDarkMode = isDarkMode
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let width = size.width
                let midY = size.height / 2.0
                let level = CGFloat(max(0.08, min(1.0, audioLevel * 3.2)))
                // Expansive fluid wave amplitude with gentle living breathing when idle
                let waveAmp = isSpeaking ? max(5.0, height * 0.48 * level) : (3.5 + sin(time * 2.0) * 1.2)

                // Fluid envelope: power 0.58 provides a wide, spread fluid body across almost the entire width
                let envelopeFunc: (CGFloat) -> CGFloat = { relX in
                    pow(sin(relX * CGFloat.pi), 0.58)
                }

                // 1. Primary Liquid Ribbon (Current A)
                var topPointsA: [CGPoint] = []
                var bottomPointsA: [CGPoint] = []
                var centerPointsA: [CGPoint] = []

                // 2. Secondary Liquid Ribbon (Current B - counter harmonic)
                var topPointsB: [CGPoint] = []
                var bottomPointsB: [CGPoint] = []

                let step: CGFloat = 2.0
                for x in stride(from: 0.0, through: width, by: step) {
                    let relX = x / width
                    let env = envelopeFunc(relX)

                    // Multi-frequency hydrodynamic harmonics
                    let p1 = (x / 28.0) + (time * 3.2)
                    let p2 = (x / 42.0) - (time * 2.4)
                    let p3 = (x / 58.0) + (time * 1.6)

                    let q1 = (x / 34.0) - (time * 2.8)
                    let q2 = (x / 50.0) + (time * 2.1)

                    // Wave A (Primary fluid body)
                    let yTopA = midY - (sin(p1) * 0.62 + cos(p2) * 0.38) * waveAmp * env
                    let yBottomA = midY + (sin(p2 * 0.95) * 0.58 + cos(p3) * 0.42) * (waveAmp * 0.95) * env
                    let yCenterA = midY + (sin(p3) * 0.52 + cos(p1) * 0.48) * (waveAmp * 0.72) * env

                    topPointsA.append(CGPoint(x: x, y: yTopA))
                    bottomPointsA.append(CGPoint(x: x, y: yBottomA))
                    centerPointsA.append(CGPoint(x: x, y: yCenterA))

                    // Wave B (Internal undulating counter-current)
                    let yTopB = midY - (sin(q1) * 0.55 + cos(q2) * 0.45) * (waveAmp * 0.75) * env
                    let yBottomB = midY + (sin(q2) * 0.50 + cos(q1) * 0.50) * (waveAmp * 0.70) * env

                    topPointsB.append(CGPoint(x: x, y: yTopB))
                    bottomPointsB.append(CGPoint(x: x, y: yBottomB))
                }

                // Construct closed volumetric fluid paths
                var fluidRibbonA = Path()
                if let firstA = topPointsA.first {
                    fluidRibbonA.move(to: firstA)
                    for pt in topPointsA.dropFirst() { fluidRibbonA.addLine(to: pt) }
                    for pt in bottomPointsA.reversed() { fluidRibbonA.addLine(to: pt) }
                    fluidRibbonA.closeSubpath()
                }

                var fluidRibbonB = Path()
                if let firstB = topPointsB.first {
                    fluidRibbonB.move(to: firstB)
                    for pt in topPointsB.dropFirst() { fluidRibbonB.addLine(to: pt) }
                    for pt in bottomPointsB.reversed() { fluidRibbonB.addLine(to: pt) }
                    fluidRibbonB.closeSubpath()
                }

                var centerPathA = Path()
                if let firstC = centerPointsA.first {
                    centerPathA.move(to: firstC)
                    for pt in centerPointsA.dropFirst() { centerPathA.addLine(to: pt) }
                }

                var topPathA = Path()
                if let firstT = topPointsA.first {
                    topPathA.move(to: firstT)
                    for pt in topPointsA.dropFirst() { topPathA.addLine(to: pt) }
                }

                var bottomPathA = Path()
                if let firstB = bottomPointsA.first {
                    bottomPathA.move(to: firstB)
                    for pt in bottomPointsA.dropFirst() { bottomPathA.addLine(to: pt) }
                }

                // Smooth color palettes for Dark vs Light mode
                let streamGradient: Gradient
                let secondaryGradient: Gradient
                if isDarkMode {
                    streamGradient = Gradient(stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color.white.opacity(0.85), location: 0.06),
                        .init(color: Color.white, location: 0.22),
                        .init(color: Color(red: 0.45, green: 0.85, blue: 1.0).opacity(0.95), location: 0.52),
                        .init(color: LiveScriptTheme.Colors.warmWhite3000K.opacity(0.95), location: 0.80),
                        .init(color: LiveScriptTheme.Colors.warmWhite3000K.opacity(0.50), location: 0.94),
                        .init(color: Color.clear, location: 1.0)
                    ])

                    secondaryGradient = Gradient(stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color(red: 0.50, green: 0.85, blue: 1.0).opacity(0.60), location: 0.15),
                        .init(color: Color(red: 0.40, green: 0.90, blue: 0.85).opacity(0.75), location: 0.50),
                        .init(color: LiveScriptTheme.Colors.warmWhite3000K.opacity(0.65), location: 0.85),
                        .init(color: Color.clear, location: 1.0)
                    ])
                } else {
                    // Light mode: Slate Black -> Radiant Amber -> Rich Cognac
                    streamGradient = Gradient(stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color(red: 0.15, green: 0.16, blue: 0.20).opacity(0.85), location: 0.06),
                        .init(color: Color(red: 0.15, green: 0.16, blue: 0.20), location: 0.22),
                        .init(color: Color(red: 0.78, green: 0.48, blue: 0.20).opacity(0.95), location: 0.52),
                        .init(color: Color(red: 0.45, green: 0.26, blue: 0.12).opacity(0.95), location: 0.80),
                        .init(color: Color(red: 0.45, green: 0.26, blue: 0.12).opacity(0.50), location: 0.94),
                        .init(color: Color.clear, location: 1.0)
                    ])

                    secondaryGradient = Gradient(stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color(red: 0.22, green: 0.22, blue: 0.28).opacity(0.60), location: 0.15),
                        .init(color: Color(red: 0.85, green: 0.55, blue: 0.25).opacity(0.70), location: 0.50),
                        .init(color: Color(red: 0.45, green: 0.26, blue: 0.12).opacity(0.60), location: 0.85),
                        .init(color: Color.clear, location: 1.0)
                    ])
                }

                let startPt = CGPoint(x: 0, y: midY)
                let endPt = CGPoint(x: width, y: midY)

                // Pass 1: Volumetric Fluid Body - Deep Layer (Atmospheric Glow)
                var deepContext = context
                deepContext.addFilter(.blur(radius: 6.5))
                deepContext.fill(
                    fluidRibbonA,
                    with: .linearGradient(streamGradient, startPoint: startPt, endPoint: endPt)
                )

                // Pass 2: Secondary Internal Fluid Ribbon (Liquid Refraction & Motion)
                var internalContext = context
                internalContext.addFilter(.blur(radius: 3.5))
                internalContext.fill(
                    fluidRibbonB,
                    with: .linearGradient(secondaryGradient, startPoint: startPt, endPoint: endPt)
                )

                // Pass 3: Soft Surface Currents (Crests & Undertows) - Anti-aliased and fluid
                var surfaceContext = context
                surfaceContext.addFilter(.blur(radius: 1.5))
                surfaceContext.stroke(
                    topPathA,
                    with: .linearGradient(streamGradient, startPoint: startPt, endPoint: endPt),
                    lineWidth: 1.8
                )
                surfaceContext.stroke(
                    bottomPathA,
                    with: .linearGradient(streamGradient, startPoint: startPt, endPoint: endPt),
                    lineWidth: 1.5
                )

                // Pass 4: Central Hydrodynamic Streamline (Soft Core Flow)
                var coreContext = context
                coreContext.addFilter(.blur(radius: 1.0))
                coreContext.stroke(
                    centerPathA,
                    with: .linearGradient(streamGradient, startPoint: startPt, endPoint: endPt),
                    lineWidth: 1.6
                )

                // Pass 5: Fluid Mist & Floating Liquid Droplets (72 Organic Spray Particles)
                let particleCount = 72
                for i in 0..<particleCount {
                    let seed = Double(i)
                    let fraction = seed / Double(particleCount)
                    let speed = 14.0 + (Double(i % 11) * 4.2)
                    let pX = fmod(width * fraction + (time * speed), width)
                    let relX = pX / width
                    let env = envelopeFunc(relX)

                    // Vertical spread dispersing organically above, within, and below the fluid stream
                    let spraySpread = (isSpeaking ? (9.5 * level) : 4.8) * env
                    let spray = sin(time * 3.2 + seed * 2.2) * spraySpread
                    let p1 = (pX / 28.0) + (time * 3.2)
                    let p3 = (pX / 58.0) + (time * 1.6)
                    let waveCenterY = midY + (sin(p3) * 0.52 + cos(p1) * 0.48) * (waveAmp * 0.72) * env
                    let pY = waveCenterY + spray

                    // Delicate droplet sizes (0.7pt to 1.8pt)
                    let pSize: CGFloat = (i % 6 == 0 ? 1.8 : (i % 2 == 0 ? 1.15 : 0.75))

                    // Organic fluid shimmer
                    let twinkle = 0.45 + 0.55 * abs(sin(time * 3.0 + seed * 1.8))
                    let alpha: Double = (isSpeaking ? 0.92 : 0.50) * Double(env) * twinkle

                    // Color gradation across the fluid span
                    let pColor: Color
                    if isDarkMode {
                        if relX < 0.35 {
                            pColor = Color.white
                        } else if relX < 0.68 {
                            pColor = Color(red: 0.55, green: 0.88, blue: 1.0)
                        } else {
                            pColor = LiveScriptTheme.Colors.warmWhite3000K
                        }
                    } else {
                        if relX < 0.35 {
                            pColor = Color(red: 0.15, green: 0.16, blue: 0.20)
                        } else if relX < 0.68 {
                            pColor = Color(red: 0.78, green: 0.48, blue: 0.20)
                        } else {
                            pColor = Color(red: 0.45, green: 0.26, blue: 0.12)
                        }
                    }

                    // Luminous halo around key droplets
                    if i % 6 == 0 {
                        let haloRect = CGRect(x: pX - pSize * 2.2, y: pY - pSize * 2.2, width: pSize * 4.4, height: pSize * 4.4)
                        context.fill(Path(ellipseIn: haloRect), with: .color(pColor.opacity(alpha * 0.28)))
                    }

                    let moteRect = CGRect(x: pX - pSize, y: pY - pSize, width: pSize * 2, height: pSize * 2)
                    context.fill(Path(ellipseIn: moteRect), with: .color(pColor.opacity(alpha)))
                }
            }
        }
        .frame(height: height)
    }
}

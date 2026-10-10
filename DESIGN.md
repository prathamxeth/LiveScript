# DESIGN SPECIFICATION: LiveScript
*Crafted following UI-UX Pro Max Design Intelligence and Impeccable Taste Principles*

## 1. Anti-Slop Design Philosophy
Traditional AI-generated interfaces suffer from predictable tropes:
- Generic purple/blue neon gradients.
- Clunky cards nested within cards with mismatched corner radiuses.
- Generic emoji used as interface icons.
- Abrupt 0ms state transitions or sluggish, over-damped linear transitions.
- Lack of physical continuity with the hardware display.

**LiveScript eliminates AI slop with Apple HIG-native rigor:**
1. **Physical Continuity:** Blends completely with the physical MacBook notch bezel using pitch `#000000` true-black backing.
2. **Hairline Subpixel Specular Highlights:** Instead of muddy drop shadows, uses a crisp 0.5pt dual-stop gradient border (`white 18%` to `white 4%`) mirroring light hitting the chamfered glass edge of Apple displays.
3. **Fluid Spring Dynamics:** Micro-tuned interactive springs (`response: 0.38s, dampingFraction: 0.72`) providing the signature Apple "fluid island" elasticity.
4. **Adaptive Geometry:** Dynamically calculates notch boundaries using `NSScreen.safeAreaInsets` and auxiliary areas. Docks flush with the physical camera on notched displays; transforms into a floating pill on external Pro Display XDR or studio monitors.
5. **Micro-Typography:** Uses Apple's `.system(size: 13, weight: .medium, design: .rounded)` with head-truncation and subtle leading gradient masks so live rolling transcriptions read naturally like a teleprompter.

---

## 2. Token Architecture & Color Palette

### Colors
- **Notch Canvas:** `NSColor(white: 0.0, alpha: 1.0)` / `#000000` (Matches physical camera housing)
- **Specular Rim Border:** `LinearGradient(colors: [white.opacity(0.18), white.opacity(0.04)], startPoint: .top, endPoint: .bottom)`
- **Active Waveform Tint:** `#34D399` (Emerald 400) to `#3B82F6` (Electric Blue) subtle gradient
- **Live Dot Indicator:** `#10B981` (Emerald 500) with breathing 1.2s pulse animation
- **Primary Text:** `Color.white.opacity(0.92)`
- **Secondary / Metadata Text:** `Color.white.opacity(0.55)`
- **Accent Interactive Fill:** `Color.white.opacity(0.08)` on hover: `Color.white.opacity(0.14)`

### Typography
- **Live Stream Text:** 13pt Rounded Medium, Tracking -0.1, Line Spacing 3pt
- **App Badge / Pill Meta:** 10.5pt Monospace / Semibold, Uppercase, Tracking +0.4
- **Timestamps:** 10pt Rounded Regular, `white.opacity(0.40)`

---

## 3. Interaction States

| State | Height | Width | Visual Elements |
|---|---|---|---|
| **Idle / Notch Rest** | Screen Top Inset (~32pt) | Notch Width (~180pt) | Flush black capsule, idle microphone glyph, subtle status dot |
| **Active Speech** | 38pt - 42pt | 340pt - 460pt (Adaptive) | Live 4-bar audio equalizer, rolling transcription text, active source glyph |
| **Expanded Review (Hover)** | 140pt - 180pt | 480pt | Multi-line conversation history (last 3-5 sentences), Copy button, Clear button |

---

## 4. UI-UX Pro Max Onboarding Experience

Following the UI-UX Pro Max *Product Demo + Features* pattern and 21st.dev shader catalog inspirations:

### A. Dynamic Shader Mesh & Ambient Drift Canvas
- **Parametric Drift Orbs:** 4-color harmonic Lissajous orbits (Electric Cyan `#00E0FF`, Deep Electric Violet `#8A2BE2`, Neon Magenta `#FF007F`, Emerald Glow `#00F5A0`) running on `TimelineView(.animation)` with smooth 60fps time coordinates.
- **Cyber Micro-Dot Matrix:** Technical 1.5px dot grid at 28px intervals with subpixel alpha overlay.
- **Vignette & Contrast Shield:** 40% deep-core obsidian scrim ensuring all foreground typography achieves **WCAG AAA (10:1+ contrast ratio)**.

### B. Multi-Step Guided Flow
1. **Welcome & Live Simulated Notch HUD:** Demonstrates the MacBook hardware camera notch expanding with simulated dual-layer live speech translation and audio equalizer bars.
2. **Audio Feed Selection & Reactive VU Meter:** Lets users toggle between *Both (Adaptive)*, *Microphone (Voice Only)*, and *System Audio (Clean Record)* while live audio levels pulse in real-time.
3. **Target Language & Voice Control:** Quick-select chips across 65+ supported languages (Spanish, English, Hindi, French, German, Japanese, etc.) and instant voice commands (`"stop"`, `"clear"`, `"quit"`).
4. **macOS System Diagnostics:** Interactive status cards checking Microphone, Screen Recording (ScreenCaptureKit), and Speech Recognition authorizations with instant deep links to System Settings.

### C. Tactile Micro-Interactions
- **RippleButtonStyle:** Every button and chip responds to clicks with spring compression (`scaleEffect(0.94)`), opacity dip, and a dynamic glowing halo.
- **Hover Radiance:** Interactive components illuminate with iridescent borders and smooth 200ms spring transitions.


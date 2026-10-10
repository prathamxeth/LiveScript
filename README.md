# LiveScript 🎙️

> **Production-Ready macOS "Dynamic Island" Audio Transcription App**  
> *Native Swift (macOS 14.0+ Sonoma / Sequoia) • Zero-Dependency • ScreenCaptureKit • On-Device Speech • Notch HUD*

LiveScript is a native macOS background utility (`LSUIElement = true`) that captures system audio and individual meeting apps (Discord, Zoom, Slack, Google Meet, Teams, Browsers), transcribes speech locally in real-time with Apple's on-device `SFSpeechRecognizer`, and docks rolling live transcriptions directly to the MacBook hardware screen notch as an animated Apple-grade Dynamic Island HUD.

---

## ✨ Features

- **100% In-Notch Experience (Atoll Architecture):** No floating app windows on your desktop! Everything—onboarding, spoken language selection, permission diagnostics, live rolling teleprompter, and the full command center—unfolds seamlessly directly from your MacBook's physical screen notch.
- **In-Notch Language Selection:** Switch on-device transcription languages on the fly right inside the notch (🇺🇸 English, 🇪🇸 Español, 🇫🇷 Français, 🇩🇪 Deutsch, 🇯🇵 日本語, 🇨🇳 中文, 🇮🇳 हिन्दी, 🇮🇹 Italiano, 🇰🇷 Korean).
- **Click-Through Transparency:** Custom hit-testing ensures clicks outside the active notch shape pass straight through to background apps, browser tabs, and desktop.
- **Zero-Latency On-Device Transcription:** Uses Apple's native `Speech` framework (`requiresOnDeviceRecognition = true`) with automatic 60-second engine reconnection and throttled 15fps UI updates for 120Hz ProMotion smoothness.
- **Micro-Compute Audio Ingestion:** Uses ScreenCaptureKit (`capturesAudio = true`) with a 2x2px 1 FPS nominal visual stream, avoiding GPU/CPU overhead.
- **Hardware Notch Snapping:** Dynamically calculates hardware notch geometry from `NSScreen.safeAreaInsets` and auxiliary areas. Docks flush with the physical camera on notched MacBooks; seamlessly converts into a floating pill on external displays (Studio Display, Pro Display XDR, etc.).
- **Fluid Dynamic Island Animations:** Interactive spring dynamics (`response: 0.38s, dampingFraction: 0.72`) with an active 4-bar equalizer visualizer driven by real-time RMS audio calculation.
- **Teleprompter Smooth Streaming:** Left-fading rolling transcript in `.system(size: 12.5, weight: .medium, design: .rounded)` with head truncation.
- **Hover & Pin Conversation History:** Click or hover to pin the notch open, inspect session word count and duration, copy with one click, or clear the transcript.
- **Optional Menu Bar Icon:** Auxiliary status bar menu for quick source and language selection, which can be hidden for a pure notch-only interface.

---

## 🏗️ Architecture

```
[ ScreenCaptureKit Audio Stream ] (AudioCaptureManager)
           │
           │  CMSampleBuffer (PCM 16kHz Mono)
           ▼
[ On-Device SFSpeechRecognizer ] (TranscriptionManager)
           │
           │  Rolling Text & Speech Detection (15 updates/sec throttle)
           ▼
[ Dynamic Notch HUD (NSPanel) ] (NotchWindowController)
           │
           │  SwiftUI Spring View + Audio Waveform + Truncated Text
           ▼
[ Physical Notch / Floating Pill ] (DynamicNotchView)
```

---

## 📂 Source Code Structure

- [Package.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Package.swift) - Swift Package Manager manifest (macOS 14.0+).
- [AppEntry.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/AppEntry.swift) - `NSApplicationDelegate` lifecycle bootstrapping and permissions.
- [AudioCaptureManager.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/Audio/AudioCaptureManager.swift) - ScreenCaptureKit audio-only stream pipeline & RMS amplitude extraction.
- [TranscriptionManager.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/Transcription/TranscriptionManager.swift) - SFSpeechRecognizer local buffer pipeline with auto-recovery.
- [NotchGeometryHelper.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/UI/NotchGeometryHelper.swift) - Accurate coordinate calculations for notched and un-notched screens.
- [DynamicNotchPanel.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/UI/DynamicNotchPanel.swift) - Transparent, non-activating floating `NSPanel`.
- [DynamicNotchView.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/UI/DynamicNotchView.swift) - SwiftUI view with spring animations, text clipping, and waveform visuals.
- [StatusBarController.swift](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/Sources/LiveScript/UI/StatusBarController.swift) - Menu bar control, app filtering, and permission deep links.
- [DESIGN.md](file:///Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio/DESIGN.md) - Design system specification and anti-slop guidelines.

---

## 🚀 Building & Running

### Option A: Direct App Bundle Launch (Recommended)
macOS privacy protection (TCC) requires camera/screen/speech utilities to run as a recognized `.app` bundle with an associated `Info.plist`:

```bash
cd /Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio
./bundle.sh
open LiveScript.app
```

### Option B: Open with Xcode
```bash
cd /Users/pratham/.gemini/antigravity-ide/scratch/DynamicNotchAudio
open Package.swift
```
Select the **LiveScript** scheme and press **`Cmd + R`**.


---

## 🔒 Permissions Setup

On first launch, macOS will request:
1. **Screen Recording Permission:** Required by ScreenCaptureKit to stream internal system and meeting app audio without routing through external cables.
2. **Speech Recognition Permission:** Required for on-device Apple Speech recognition.

You can verify and jump directly to System Settings using the Menu Bar status icon under **Permissions Status**.

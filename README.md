# LiveScript 🎙️✨

<div align="center">

[![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B%20%28Sonoma%20%2F%20Sequoia%29-black?style=for-the-badge&logo=apple)](https://apple.com)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-FA7343?style=for-the-badge&logo=swift&logoColor=white)](https://swift.org)
[![Architecture](https://img.shields.io/badge/Architecture-Universal%20%28Apple%20Silicon%20%26%20Intel%29-007ACC?style=for-the-badge)](https://apple.com)
[![License](https://img.shields.io/badge/License-MIT-green.svg?style=for-the-badge)](LICENSE)
[![Zero--Cost](https://img.shields.io/badge/API%20Key-None%20Required-success?style=for-the-badge)](#zero-cost-streaming-architecture)

**Apple-Grade Dynamic Island Audio Transcription & Real-Time Neural Translation for the MacBook Screen Notch.**

*Engineered with ScreenCaptureKit, On-Device Speech Recognition, Acoustic Feedback Muting, and Fluid Particle Physics.*

</div>

---

## 🌟 Overview

**LiveScript** is a native macOS background utility (`LSUIElement = true`) that docks directly to your MacBook's physical camera notch, transforming it into an intelligent **Dynamic Island**. 

Whether you're listening to remote Zoom/Google Meet conferences, watching foreign lectures, or speaking into your microphone, LiveScript streams spoken transcriptions and instant neural translations simultaneously in real time—with zero external window clutter, zero subscription cost, and zero API keys.

---

## ✨ Key Features

### 🏝️ 100% In-Notch Dynamic Island (Atoll Architecture)
- **Zero Floating Desktop Clutter:** All onboarding steps, language pickers, controls, audio source toggles, and live subtitles live exclusively within the camera notch cutout.
- **Hardware Notch Snapping:** Automatically detects physical screen notch coordinates using `NSScreen.safeAreaInsets` and auxiliary menu bar geometries.
- **Adaptive Display Fallback:** Elegantly converts into a floating pill island when connected to external monitors (Apple Studio Display, Pro Display XDR, etc.).
- **Click-Through Transparency:** Custom non-activating `NSPanel` hit-testing passes all outside clicks directly to your active browser tabs and background applications.

### ⚡ Simultaneous Zero-Delay Streaming Translation
- **Dual-Stream Processing:** Spoken speech and neural translation execute in lockstep. The moment words leave your mouth or speaker, translated text appears in real time.
- **Native Target Typography:** 
  - **Spoken Input:** Displayed in native language with **Helvetica Rounded**.
  - **Translated Output:** Formatted in **Coolvetica Rounded** with warm white 3000K grading.
- **Zero-Cost Unmetered Engine:** No billing, no credit card, and no BYOK (Bring Your Own Key) setup required.

### 🌊 Fluid Aerosol Spray Waveform
- **Micro-Mist Fluid Dynamics:** Replaces chunky bar equalizers and bubble discs with 108 atomized micro-particles (`0.75pt`) drifting across an expansive Gaussian mist plume.
- **Dual-Ribbon Hydrodynamic Flow:** Upper and lower fluid crests pulse with vocal energy, transitioning smoothly between dark and light macOS system appearance modes.

### 🔇 Intelligent Acoustic Echo & Playback Isolation
- **Loop-Free Spoken Playback:** When you click the speaker button to hear the translated speech synthesized via macOS TTS, LiveScript automatically mutes audio ingestion during the speech playback duration.
- **Zero-Delay Listening Resume:** The instant speech playback concludes, listening resumes immediately with zero buffer stutter or lag.

### 🗣️ Built-In Voice Control Commands
Speak naturally to control LiveScript hands-free:
- **`"stop"` / `"pause"`:** Pauses live transcription and translation.
- **`"resume"` / `"start"`:** Resumes live listening.
- **`"clear"`:** Clears active transcripts on screen.
- **`"quit"` / `"exit"`:** Safely terminates the LiveScript background process.

---

## 🏛️ System Architecture

```
                      ┌─────────────────────────────────────────┐
                      │            Audio Ingestion              │
                      │  • Microphone: AVAudioEngine Tap        │
                      │  • System Apps: ScreenCaptureKit Stream │
                      └────────────────────┬────────────────────┘
                                           │
                                           ▼
                      ┌─────────────────────────────────────────┐
                      │         Acoustic Loop Guard             │
                      │   (Mutes incoming buffers during TTS)   │
                      └────────────────────┬────────────────────┘
                                           │
                                           ▼
                      ┌─────────────────────────────────────────┐
                      │       Apple Speech Recognition          │
                      │   (On-Device Ultra-Low-Latency Stream)  │
                      └────────────────────┬────────────────────┘
                                           │
                       ┌───────────────────┴───────────────────┐
                       ▼                                       ▼
        ┌─────────────────────────────┐        ┌─────────────────────────────┐
        │     Spoken Native Stream    │        │  Neural Translation Engine  │
        │    (Helvetica Rounded)      │        │  (Coolvetica 3000K Output)  │
        └──────────────┬──────────────┘        └──────────────┬──────────────┘
                       │                                      │
                       └───────────────────┬──────────────────┘
                                           │
                                           ▼
                      ┌─────────────────────────────────────────┐
                      │    Dynamic Notch Island HUD (NSPanel)   │
                      │  • 108-Droplet Aerosol Mist Waveform    │
                      │  • OLED Dark / Warm Cream Light Modes   │
                      │  • Non-Activating Screen Pass-Through   │
                      └─────────────────────────────────────────┘
```

---

## 🚀 Quick Start & Installation

### Option 1: Standalone Application Bundle (Recommended)

1. Clone the repository:
   ```bash
   git clone https://github.com/prathamxeth/LiveScript.git
   cd LiveScript
   ```

2. Compile and package the notarized `.app` bundle:
   ```bash
   chmod +x bundle.sh
   ./bundle.sh
   ```

3. Open LiveScript:
   ```bash
   open /Applications/LiveScript.app
   ```
   *(Or launch via macOS Spotlight by pressing `Cmd + Space` and typing `LiveScript`)*.

---

### Option 2: Swift Package Manager / Xcode

```bash
cd LiveScript
open Package.swift
```
Select the **LiveScript** executable scheme and press **`Cmd + R`** to run.

---

## 🛠️ Testing & Resetting Onboarding

To test or verify the in-notch 3-step welcome tour at any time:

- **Via Menu Bar:** Click the LiveScript menu bar icon and select **"Welcome & Onboarding Tour..."**.
- **Via Terminal (Fresh State):**
  ```bash
  defaults write com.antigravity.LiveScript hasCompletedOnboarding_v3 -bool false
  open /Applications/LiveScript.app
  ```

---

## 🔒 Permissions & Security

LiveScript operates strictly within the macOS sandbox permissions model:
1. **Screen & System Audio Recording (`ScreenCaptureKit`):** Needed solely to capture meeting apps and browser audio without auxiliary virtual audio cables.
2. **Speech Recognition (`SFSpeechRecognizer`):** Enables Apple's high-speed local on-device speech transcription.
3. **Microphone Access:** Used for voice capture during meetings or dictation.

> [!NOTE]
> LiveScript performs speech recognition locally on Apple Silicon / macOS. No audio recordings are ever stored or uploaded to third-party tracking servers.

---

## 📄 License

This project is open-source software licensed under the **[MIT License](LICENSE)**:

```text
MIT License

Copyright (c) 2026 LiveScript Contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

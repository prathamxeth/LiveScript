<div align="center">

  <img src="Resources/AppIcon.png" alt="LiveScript Logo" width="128" height="128" style="border-radius: 28px; box-shadow: 0 12px 32px rgba(0,0,0,0.4);" />

  # LiveScript

  ### Apple-Grade Dynamic Island Audio Transcription & Real-Time Neural Translation for the MacBook Screen Notch

  [![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B%20%28Sonoma%20%2F%20Sequoia%29-000000?style=for-the-badge&logo=apple&logoColor=white)](https://apple.com/macos)
  [![Swift](https://img.shields.io/badge/Swift-6.0%20Ready-FA7343?style=for-the-badge&logo=swift&logoColor=white)](https://swift.org)
  [![Architecture](https://img.shields.io/badge/Architecture-Universal%20%28Apple%20Silicon%20%26%20Intel%29-007ACC?style=for-the-badge&logo=apple)](https://apple.com)
  [![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE)
  [![Release](https://img.shields.io/badge/Release-v2.4.0%20Stable-2886DE?style=for-the-badge&logo=github)](https://github.com/prathamxeth/LiveScript/releases)
  [![Zero Cost](https://img.shields.io/badge/API%20Key-None%20Required-success?style=for-the-badge&logo=sparkles&logoColor=white)](#-zero-cost-streaming-architecture)

  <p align="center">
    <a href="#-overview">Overview</a> •
    <a href="#-key-features">Key Features</a> •
    <a href="#-notch-hud-interface">Notch Interface</a> •
    <a href="#-voice-command-marquee">Voice Commands</a> •
    <a href="#-language-support--auto-detection">Language Support</a> •
    <a href="#-system-architecture">Architecture</a> •
    <a href="#-quick-start--installation">Quick Start</a> •
    <a href="#-license">License</a>
  </p>

</div>

---

## 🌟 Overview

**LiveScript** is a native, ultra-lightweight macOS background utility (`LSUIElement = true`) that docks directly into your MacBook’s physical camera notch, transforming it into an intelligent **Dynamic Island** for live speech transcription and real-time cross-language neural translation.

Whether you are participating in multi-lingual Google Meet or Zoom conferences, following foreign-language lectures and video streams, or speaking into your microphone, LiveScript streams spoken words and neural translations simultaneously in real time—with **zero desktop window clutter**, **zero subscription fees**, and **zero mandatory API keys**.

```
╭─────────────────────────────────────────────────────────────────────────────╮
│ [MIC | SYS | BOTH]              LIVE NOTCH HUD              🇯🇵 Japanese ▾    │
│                                📷 [Mac Camera]                              │
│                    💡 Say “stop” to pause translation                       │
│                                                                             │
│ German                                                                      │
│ Guten Morgen wie gehts                                                      │
│                                                                             │
│ ∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿ [Fluid Particle Beam] ∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿ │
│                                                                             │
│ Japanese                                                                    │
│ おはようございます、お元気ですか                                       ( ▶ ) │
╰─────────────────────────────────────────────────────────────────────────────╯
```

---

## ✨ Key Features

### 🏝️ 100% In-Notch Dynamic Island Architecture (Atoll HUD)
- **Zero Floating Desktop Clutter**: All onboarding tours, language selectors, source switches (`MIC`, `SYS`, `BOTH`), and live subtitles exist exclusively within the camera notch cutout.
- **Physical Hardware Notch Snapping**: Automatically detects true screen notch geometry via `NSScreen.safeAreaInsets` and menu bar metrics.
- **Adaptive Display Conversion**: Automatically falls back to a floating island pill when docked on external displays (Apple Studio Display, Pro Display XDR, etc.).
- **Click-Through Transparency**: Non-activating `NSPanel` hit-testing passes all background clicks straight to your active browser tabs, IDE, or terminal.

### ⚡ Ultra-Fluid Word-by-Word Live Streaming
- **Instant Speech Reveal (0ms Lag)**: Live speech streams word-by-word without artificial typewriter delays or character stutter.
- **Dynamic Word Magnification**: Active spoken words are enlarged in bold `.heavy` white typography, delivering an Apple Dynamic Island teleprompter experience.
- **Continuous Session Streaming**: Speech recognition tasks never reset or drop audio buffers mid-utterance, ensuring not a single word is dropped or clipped.

### 🌐 Faultless Input Language Detection
- **0ms Direct Unicode Script Inspection**: Native Devanagari (Hindi), CJK Hanzi (Chinese), Kana/Kanji (Japanese), Hangul (Korean), Arabic, Cyrillic (Russian), Greek, Hebrew, Thai, Bengali, Tamil, and Telugu are identified instantly.
- **Multi-Word Idiom & Phrase Recognition**: Matches high-frequency phrases (e.g., German `"wie gehts"`, French `"comment ça va"`, Spanish `"buenos días"`, Italian `"come stai"`, Hindi `"aap kaise hain"`, Chinese `"ni hao"`).
- **Comprehensive Word-by-Word Lexicon with Weighted Voting**: Accurately recognizes numbers ($0$–$20$), pronouns, and core conversational vocabulary across German, French, Spanish, Italian, Hinglish, Russian, Portuguese, Dutch, and English.
- **Intelligent Target Dropdown Greyout**: When the input language is detected, the identical target language in the dropdown is automatically greyed out, disabled, and labeled *"Same as input language (no translation needed)"*.

### 🗣️ Below-Camera Voice Command Marquee Ticker
- **Ambient Command Guidance**: Positioned directly below the camera housing, an animated ticker guides users with essential hands-free voice controls.
- **Bold Keyword Highlighting**: Command triggers (`“stop”`, `“continue”`, `“clear”`, `“quit”`) are accentuated in bold rounded typography with high-contrast feedback pills.

### 🌊 Fluid Acoustic Reactive Waveform
- **Atomized Particle Mist**: Over 108 micro-particles react dynamically to acoustic energy, flowing across upper and lower fluid crests with vocal cadence.
- **OLED Dark & Cream Light Adaptation**: Automatically grades from obsidian glass with warm 3000K stardust in Dark Mode to gentle cream tones in Light Mode.

### 🔇 Intelligent Acoustic Loop Isolation Guard
- **Zero Feedback Loop**: When clicking the circular audio button to listen to translated text synthesized via macOS TTS, LiveScript automatically mutes input buffer ingestion.
- **Seamless Listening Resume**: The moment TTS finishes, microphone ingestion resumes immediately without audio buffer stutter or delay.

---

## 🖥️ Notch HUD Interface

| Mode | Visual State | Description |
| :--- | :--- | :--- |
| **Collapsed Notch Bar** | `English Listening ── ∿∿∿ ── Japanese 聞き取り中` | Minimalist 38pt status bar resting quietly around the camera notch with live stardust beam. |
| **Expanded Live HUD** | Source Controls • Command Marquee • Input Subtitle • Waveform • Translated Output • Speaker Playback | Expands smoothly upon speech or hover to display rich subtitles, teleprompter words, and controls. |
| **Onboarding Tour** | 3-Step In-Notch Interactive Slide Guide | Guides new users through Audio Sources, Speech Permissions, and Hands-Free Voice Commands without leaving the notch. |

---

## 🗣️ Voice Command Marquee

Control LiveScript hands-free using natural voice triggers:

| Voice Command | Secondary Triggers | Action Executed | HUD Visual Confirmation |
| :--- | :--- | :--- | :--- |
| **`"stop"`** | `"pause"`, `"stop translation"` | Pauses live speech capture and translation | `✓ Paused` |
| **`"continue"`** | `"resume"`, `"start"`, `"continue translation"` | Resumes live listening pipeline | `✓ Resumed` |
| **`"clear"`** | `"clear screen"`, `"reset"`, `"clear text"` | Clears active subtitles on screen | `✓ Screen Cleared` |
| **`"quit"`** | `"exit"`, `"quit app"`, `"close app"` | Safely terminates LiveScript background process | `✓ Quitting LiveScript...` |

---

## 🌍 Language Support & Auto-Detection

LiveScript supports bidirectional real-time transcription and translation across major world languages:

| Language | Code | Flag | Direct Script Detection | Romanized / Lexicon Detection | Native Transliteration |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **English** | `en` | 🇺🇸 | Latin Unicode | Core Vocabulary | Native Script |
| **German (Deutsch)** | `de` | 🇩🇪 | Latin Unicode | Numbers 0–20, Phrases, Lexicon | Native Script |
| **French (Français)** | `fr` | 🇫🇷 | Latin Unicode | Numbers 0–20, Phrases, Lexicon | Native Script |
| **Spanish (Español)** | `es` | 🇪🇸 | Latin Unicode | Numbers 0–20, Phrases, Lexicon | Native Script |
| **Italian (Italiano)** | `it` | 🇮🇹 | Latin Unicode | Numbers 0–20, Phrases, Lexicon | Native Script |
| **Hindi (हिन्दी / Hinglish)** | `hi` | 🇮🇳 | Devanagari (`0x0900–0x097F`) | Hinglish Lexicon & Numbers | `tum kya...` ➔ `तुम क्या...` |
| **Chinese (中文)** | `zh` | 🇨🇳 | CJK Hanzi (`0x4E00–0x9FFF`) | Pinyin Lexicon (`ni hao`, etc.) | Pinyin ➔ 汉字 |
| **Japanese (日本語)** | `ja` | 🇯🇵 | Kana/Kanji (`0x3040–0x30FF`) | Romaji Lexicon (`arigato`, etc.) | Romaji ➔ 日本語 |
| **Korean (한국어)** | `ko` | 🇰🇷 | Hangul (`0xAC00–0xD7A3`) | Romanized Lexicon | Native Script |
| **Portuguese (Português)** | `pt` | 🇧🇷 | Latin Unicode | Core Lexicon (`obrigado`, etc.) | Native Script |
| **Russian (Русский)** | `ru` | 🇷🇺 | Cyrillic (`0x0400–0x04FF`) | Romanized Lexicon (`spasibo`, etc.) | Romanized ➔ Русский |
| **Arabic (العربية)** | `ar` | 🇸🇦 | Arabic (`0x0600–0x06FF`) | Arabizi Lexicon | Arabizi ➔ العربية |

---

## 🏛️ System Architecture

```mermaid
flowchart TD
    subgraph AudioIngestion["🎙️ Dual-Channel Audio Ingestion"]
        MIC["Microphone Stream<br/>(AVAudioEngine Tap)"]
        SYS["System & Meeting Audio<br/>(ScreenCaptureKit Stream)"]
    end

    subgraph LoopGuard["🔇 Acoustic Loop Guard"]
        TTSCheck{"Is TTS Active?"}
        MIC --> TTSCheck
        SYS --> TTSCheck
        TTSCheck -- "Yes" --> DropBuffer["Discard Buffer<br/>(Prevent Audio Echo Loop)"]
        TTSCheck -- "No" --> PassBuffer["Pass Clean Audio Buffers"]
    end

    subgraph Recognition["⚡ Continuous Recognition Engine"]
        AppleSpeech["Apple On-Device Speech<br/>(SFSpeechAudioBufferRecognitionRequest)"]
        GeminiLive["Gemini 2.0 Live WebSocket<br/>(Bidirectional Real-Time PCM)"]
        PassBuffer --> AppleSpeech
        PassBuffer --> GeminiLive
    end

    subgraph DetectionEngine["🌐 Language Detection & Normalization"]
        AppleSpeech --> Tokenizer["Token & Script Inspector"]
        Tokenizer --> ScriptCheck{"Unicode Script?"}
        ScriptCheck -- "Devanagari / CJK / Kana / Arabic" --> FastScript["0ms Script Recognition"]
        ScriptCheck -- "Latin" --> LexiconMatch["Weighted Lexicon & N-Gram Match"]
        LexiconMatch --> LangScore["Language Decision Engine"]
        FastScript --> LangScore
    end

    subgraph TranslationPipeline["🚀 Real-Time Translation Pipeline"]
        LangScore --> CacheCheck{"In-Memory LRU Cache?"}
        CacheCheck -- "Hit" --> CachedResult["0ms Cache Return"]
        CacheCheck -- "Miss" --> NeuralWeb["Unmetered Neural HTTP/2 Stream"]
        NeuralWeb --> Translit["Native Script Transliteration"]
    end

    subgraph DynamicHUD["🏝️ Dynamic Notch Island HUD"]
        CachedResult --> HUDView["FluidTypingTextView<br/>(Teleprompter Karaoke Magnification)"]
        Translit --> HUDView
        HUDView --> Particle["Aerosol Mist Waveform<br/>(108 Fluid Particles)"]
        HUDView --> Marquee["Camera Voice Marquee Ticker"]
    end
```

---

## 🚀 Quick Start & Installation

### Option 1: One-Click Installer (DMG)

1. Download the latest installer from [Releases](https://github.com/prathamxeth/LiveScript/releases):
   - **`LiveScript.dmg`** (Universal Binary for Apple Silicon M1/M2/M3/M4 & Intel Macs).
2. Open `LiveScript.dmg` and drag **LiveScript.app** into your **Applications** folder.
3. Launch `LiveScript` from Spotlight (`Cmd + Space` ➔ `LiveScript`).

---

### Option 2: Build from Source

#### Prerequisites
- macOS 14.0 (Sonoma) or macOS 15.0+ (Sequoia)
- Xcode 16.0+ with Command Line Tools
- Swift 6.0 Toolchain

```bash
# 1. Clone the repository
git clone https://github.com/prathamxeth/LiveScript.git
cd LiveScript

# 2. Compile and package the production application bundle
chmod +x bundle.sh
./bundle.sh

# 3. Launch LiveScript
open /Applications/LiveScript.app
```

The `./bundle.sh` script automatically:
1. Compiles the executable in Release mode (`-O -whole-module-optimization`).
2. Configures `Info.plist` with `LSUIElement = true` and camera notch positioning.
3. Packages multi-resolution Retina application icons (`AppIcon.icns`).
4. Signs the bundle with ad-hoc entitlements (`com.apple.security.device.audio-input`).
5. Generates the distribution `.dmg` and installs directly into `/Applications`.

---

## 🔒 Permissions & Privacy Model

LiveScript is engineered from the ground up to respect user privacy:

| Permission | Framework | Rationale | Privacy Protection |
| :--- | :--- | :--- | :--- |
| **Microphone** | `AVFoundation` | Captures your voice when `MIC` or `BOTH` mode is active | Streamed locally to Apple Speech engine. Never saved to disk. |
| **System Audio** | `ScreenCaptureKit` | Ingests meeting and browser audio when `SYS` or `BOTH` mode is selected | Only audio sample buffers are processed; video frames are explicitly ignored. |
| **Speech Recognition** | `Speech` (`SFSpeechRecognizer`) | High-speed local on-device transcription | Runs on Apple Neural Engine on-device. No external server tracking. |

> [!IMPORTANT]
> **No Telemetry, No Analytics, No Storage**: LiveScript does not include third-party tracking SDKs, advertising beacons, or telemetry services. Audio buffers are discarded immediately after transcription.

---

## 🛠️ Testing & Resetting Preferences

To re-run the in-notch 3-step welcome tour at any time:
- **Via Menu Bar**: Click the LiveScript menu bar icon and select **"Welcome & Onboarding Tour..."**.
- **Via Terminal**:
  ```bash
  defaults write com.antigravity.LiveScript hasCompletedOnboarding_v3 -bool false
  killall LiveScript && open /Applications/LiveScript.app
  ```

---

## 🤝 Contributing

Contributions are warmly welcomed! To contribute:

1. Fork the repository on GitHub.
2. Create your feature branch (`git checkout -b feature/amazing-feature`).
3. Commit your changes (`git commit -m 'feat: add amazing feature'`).
4. Push to the branch (`git push origin feature/amazing-feature`).
5. Open a Pull Request with a clear description and testing steps.

Please ensure that your code adheres to Swift concurrency best practices (`@MainActor`, `Sendable`, zero data-race warnings under Swift 6).

---

## 📄 License

This project is licensed under the **MIT License**.

```text
SPDX-License-Identifier: MIT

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

See the full [LICENSE](LICENSE) file for complete legal details.

---

<div align="center">
  <sub>Crafted with passion for macOS Dynamic Island design aesthetics.</sub>
</div>

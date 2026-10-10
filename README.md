<div align="center">

  <img src="Resources/AppIcon.png" alt="LiveScript Logo" width="100" height="100" style="border-radius: 22px;" />

  # LiveScript

  **Dynamic Island Audio Transcription & Real-Time Neural Translation for the MacBook Screen Notch.**

  [![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B-black?style=flat-square&logo=apple&logoColor=white)](https://apple.com/macos)
  [![Swift](https://img.shields.io/badge/Swift-6.0-FA7343?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
  [![License](https://img.shields.io/badge/License-MIT-3DA639?style=flat-square)](LICENSE)
  [![Architecture](https://img.shields.io/badge/Arch-Universal%20(Apple%20Silicon%20%2B%20Intel)-007ACC?style=flat-square)](https://apple.com)
  [![Zero Cost](https://img.shields.io/badge/Cost-100%25%20Free%20%26%20Unmetered-success?style=flat-square)](#)

</div>

---

## 🌟 Overview

**LiveScript** is a native macOS background utility (`LSUIElement`) that docks directly into the physical camera notch of your MacBook, converting it into an intelligent **Dynamic Island HUD** for live audio subtitles and instant cross-language translation.

```
╭─────────────────────────────────────────────────────────────────────────────╮
│ [MIC | SYS | BOTH]              LIVE NOTCH HUD              🇯🇵 Japanese ▾    │
│                                📷 [Mac Camera]                              │
│                    💡 Say “stop” to pause translation                       │
│ German                                                                      │
│ Guten Morgen wie gehts                                                      │
│ ∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿ [Fluid Particle Beam] ∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿∿ │
│ Japanese                                                                    │
│ おはようございます、お元気ですか                                       ( ▶ ) │
╰─────────────────────────────────────────────────────────────────────────────╯
```

---

## ✨ Features

- **🏝️ 100% In-Notch Dynamic Island**: Snaps directly to physical MacBook notch bounds (`safeAreaInsets`). Non-activating `NSPanel` click-through preserves desktop focus.
- **⚡ Ultra-Fluid Word-by-Word Streaming**: Zero-latency speech reveal with dynamic teleprompter word magnification and zero dropped buffers.
- **🌐 Faultless Input Language Detection**: 0ms Unicode script detection (Hindi Devanagari, Chinese, Japanese, Arabic, Russian, Korean, etc.), multi-word idioms, and weighted lexicon recognition across German, French, Spanish, Italian, Hinglish, and English.
- **🗣️ Below-Camera Voice Command Marquee**: Ambient ticker guiding hands-free control (`“stop”`, `“continue”`, `“clear”`, `“quit”`).
- **🌊 Fluid Aerosol Waveform**: 108 acoustic micro-particles react dynamically to speech energy in dark & light modes.
- **🔇 Acoustic Echo Guard**: Prevents feedback loops by automatically muting ingestion during synthesized speech playback.

---

## 🗣️ Hands-Free Voice Commands

| Command | Action | Confirmation Pill |
| :--- | :--- | :--- |
| **`"stop"` / `"pause"`** | Pause live transcription | `✓ Paused` |
| **`"continue"` / `"resume"`** | Resume live listening | `✓ Resumed` |
| **`"clear"`** | Clear active screen text | `✓ Screen Cleared` |
| **`"quit"` / `"exit"`** | Terminate background app | `✓ Quitting LiveScript...` |

---

## 🔒 Privacy

- **On-Device Speech**: Powered by Apple's on-device `SFSpeechRecognizer`.
- **System Audio**: Ingested via Apple `ScreenCaptureKit` (audio only; video discarded).
- **Zero Tracking**: No telemetry, no analytics, and no cloud audio storage.

---

## 📄 License

Distributed under the **[MIT License](LICENSE)**.

```text
SPDX-License-Identifier: MIT
Copyright (c) 2026 LiveScript Contributors
```

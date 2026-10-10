<div align="center">

  <img src="Resources/AppIcon.png" alt="LiveScript Logo" width="104" height="104" style="border-radius: 24px; box-shadow: 0 8px 24px rgba(0,0,0,0.35);" />

  # LiveScript

  **Dynamic Island Audio Transcription & Real-Time Neural Translation for the MacBook Screen Notch.**

  [![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B-black?style=flat-square&logo=apple&logoColor=white)](https://apple.com/macos)
  [![Swift](https://img.shields.io/badge/Swift-6.0-FA7343?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
  [![Architecture](https://img.shields.io/badge/Arch-Universal%20(Apple%20Silicon%20%2B%20Intel)-007ACC?style=flat-square)](https://apple.com)
  [![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=flat-square)](LICENSE)
  [![Zero Cost](https://img.shields.io/badge/Cost-100%25%20Free%20%26%20Unmetered-success?style=flat-square)](#)

  <p align="center">
    <a href="https://prathamxeth.github.io/LiveScript/">Website</a> •
    <a href="#-overview">Overview</a> •
    <a href="#-features">Features</a> •
    <a href="#-hands-free-voice-commands">Commands</a> •
    <a href="#-supported-languages--detection">Languages</a> •
    <a href="#-privacy--architecture">Privacy</a> •
    <a href="#-license">License</a>
  </p>

</div>

---

## 🌟 Overview

**LiveScript** is a native macOS background utility (`LSUIElement = true`) that docks directly into the physical camera notch of your MacBook, converting it into an intelligent **Dynamic Island HUD** for live audio subtitles and instant cross-language translation.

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

- **🏝️ 100% In-Notch Dynamic Island**: Snaps directly to physical MacBook notch bounds (`safeAreaInsets`). Converts automatically into a floating pill island when connected to external monitors.
- **⚡ Ultra-Fluid Word-by-Word Streaming**: Zero-latency speech reveal with dynamic teleprompter active-word magnification (`.heavy` typography) and zero audio buffer drops.
- **🌐 Faultless Input Language Detection**: 0ms Unicode script detection, multi-word idiom matching, and weighted lexicon recognition across major world languages.
- **🗣️ Below-Camera Voice Command Marquee**: Ambient ticker guiding hands-free control (`“stop”`, `“continue”`, `“clear”`, `“quit”`).
- **🌊 Fluid Aerosol Waveform**: 108 acoustic micro-particles react dynamically to speech energy in dark obsidian and warm cream light modes.
- **🔇 Acoustic Echo Guard**: Prevents feedback loops by automatically muting ingestion during synthesized speech playback.

---

## 🗣️ Hands-Free Voice Commands

| Command | Triggers | Action Executed | Confirmation Pill |
| :--- | :--- | :--- | :--- |
| **`"stop"`** | `"pause"`, `"stop translation"` | Pause live transcription & translation | `✓ Paused` |
| **`"continue"`** | `"resume"`, `"start"`, `"continue translation"` | Resume live listening pipeline | `✓ Resumed` |
| **`"clear"`** | `"clear screen"`, `"reset"`, `"clear text"` | Clear active subtitles on screen | `✓ Screen Cleared` |
| **`"quit"`** | `"exit"`, `"quit app"`, `"close app"` | Terminate background process | `✓ Quitting LiveScript...` |

---

## 🌍 Supported Languages & Detection

| Language | Code | Detection Mode | Native Script Output |
| :--- | :---: | :--- | :--- |
| **English** | `en` | Latin Lexicon & Natural Language Model | English (Latin) |
| **German** | `de` | Numbers 0–20, Lexicon (*neun*, *danke*, etc.) | Deutsch |
| **French** | `fr` | Numbers 0–20, Phrases (*bonjour*, *merci*, etc.) | Français |
| **Spanish** | `es` | Numbers 0–20, Lexicon (*hola*, *gracias*, etc.) | Español |
| **Italian** | `it` | Numbers 0–20, Lexicon (*ciao*, *grazie*, etc.) | Italiano |
| **Hindi** | `hi` | Devanagari Unicode (`0x0900–0x097F`) + Romanized Hinglish | हिन्दी (`tum kya...` ➔ `तुम क्या...`) |
| **Chinese** | `zh` | CJK Ideographs (`0x4E00–0x9FFF`) + Pinyin Lexicon | 中文 (Pinyin ➔ 汉字) |
| **Japanese** | `ja` | Kana/Kanji (`0x3040–0x30FF`) + Romaji Lexicon | 日本語 (Romaji ➔ 日本語) |
| **Korean** | `ko` | Hangul Unicode (`0xAC00–0xD7A3`) + Romanized Lexicon | 한국어 |
| **Portuguese** | `pt` | Latin Lexicon (*obrigado*, *bom dia*, etc.) | Português |
| **Russian** | `ru` | Cyrillic Unicode (`0x0400–0x04FF`) + Romanized Lexicon | Русский |
| **Arabic** | `ar` | Arabic Unicode (`0x0600–0x06FF`) + Arabizi Lexicon | العربية |

---

## 🔒 Privacy & Architecture

| Layer | Technology | Privacy & Behavior |
| :--- | :--- | :--- |
| **Microphone Input** | `AVAudioEngine` Tap | Local speech buffers only. Zero audio saved to disk. |
| **System Audio** | `ScreenCaptureKit` | Ingests meeting & app audio. Video frames discarded. |
| **Speech Engine** | `SFSpeechRecognizer` | On-device Apple Silicon neural processing. |
| **Telemetry** | None | Zero tracking, zero analytics, zero external logging. |

---

## 📄 License

LiveScript is distributed under the **[MIT License](LICENSE)**:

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
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
```

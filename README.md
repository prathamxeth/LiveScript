<div align="center">

  <img src="src-tauri/icons/128x128.png" alt="LiveScript Logo" width="104" height="104" style="border-radius: 24px; box-shadow: 0 8px 24px rgba(0,0,0,0.35);" />

  # LiveScript

  **Dynamic Island Audio Transcription & Real-Time Neural Translation for the MacBook Screen Notch.**

  [![Platform](https://img.shields.io/badge/Platform-macOS%2013.0%2B-black?style=flat-square&logo=apple&logoColor=white)](https://apple.com/macos)
  [![Tauri](https://img.shields.io/badge/Tauri-v2-24C8D8?style=flat-square&logo=tauri&logoColor=white)](https://v2.tauri.app)
  [![Rust](https://img.shields.io/badge/Rust-Backend-DEA584?style=flat-square&logo=rust&logoColor=black)](https://www.rust-lang.org)
  [![React](https://img.shields.io/badge/React-TypeScript-61DAFB?style=flat-square&logo=react&logoColor=black)](https://react.dev)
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

## 📦 macOS Installation & Verification

> [!NOTE]
> **Notarization Disclosure**: LiveScript is free, open-source software distributed **without an Apple Developer ID signature or Apple notarization**. The universal macOS DMG (`arm64` + `x86_64`, macOS 13.0+) is ad-hoc signed during CI builds.

Because the app is not notarized by Apple, macOS Gatekeeper will show an **"unidentified developer"** / **"cannot be verified"** warning on first launch. **Do not disable Gatekeeper globally.** Instead, use the safe per-app Finder method below:

### 1. Verify the DMG SHA-256 Checksum (Recommended)
Compare the downloaded DMG against the SHA-256 hash published in the `checksums-macos-15-intel` workflow artifact on the release:

```bash
shasum -a 256 ~/Downloads/LiveScript_1.0.0_universal.dmg
```

### 2. Install via Finder
1. Double-click `LiveScript_1.0.0_universal.dmg` to mount it.
2. Drag **`LiveScript.app`** into your **`Applications`** folder.
3. Eject the mounted DMG volume.

### 3. First Launch (Per-App Gatekeeper Bypass)
1. Open **`Applications`** in Finder.
2. **Control-click** (or right-click) **`LiveScript.app`** and choose **Open**, then click **Open** in the confirmation dialog.
   - *(On macOS Sequoia 15+ where Open is blocked on first double-click: open **System Settings → Privacy & Security**, scroll to the Security section, and click **Open Anyway** next to LiveScript.)*
3. Grant **Microphone** and **Screen Recording** permissions when prompted so LiveScript can capture live speech and meeting audio.

### 4. Updates, Permissions (TCC) & Keychain Notes
- Because the app is ad-hoc signed (no Apple Team ID), macOS ties **Microphone / Screen Recording** permissions and **Keychain** (`groq-api-key`) access to the binary's code hash (`CDHash`).
- Permissions persist across normal restarts of the same version, but **replacing `LiveScript.app` during an update may require re-granting Screen Recording/Microphone permissions or re-authorizing Keychain access**.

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

<div align="center">

  <img src="src-tauri/icons/128x128.png" alt="LiveScript Logo" width="104" height="104" style="border-radius: 24px; box-shadow: 0 8px 24px rgba(0,0,0,0.35);" />

  # LiveScript

  **Dynamic Island Audio Transcription & Real-Time Neural Translation for macOS, Windows, and Linux.**

  [![Platform](https://img.shields.io/badge/Platform-macOS%2013.0%2B%20%7C%20Windows%20%7C%20Linux-black?style=flat-square)](https://github.com/prathamxeth/LiveScript/releases/tag/v1.0.0)
  [![Tauri](https://img.shields.io/badge/Tauri-v2-24C8D8?style=flat-square&logo=tauri&logoColor=white)](https://v2.tauri.app)
  [![Rust](https://img.shields.io/badge/Rust-Backend-DEA584?style=flat-square&logo=rust&logoColor=black)](https://www.rust-lang.org)
  [![React](https://img.shields.io/badge/React-TypeScript-61DAFB?style=flat-square&logo=react&logoColor=black)](https://react.dev)
  [![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=flat-square)](LICENSE)
  [![Zero Cost](https://img.shields.io/badge/Cost-100%25%20Free%20%26%20BYOK-success?style=flat-square)](#)

  <p align="center">
    <a href="https://prathamxeth.github.io/LiveScript/">Website</a> •
    <a href="https://github.com/prathamxeth/LiveScript/releases/tag/v1.0.0">Releases (v1.0.0)</a> •
    <a href="#-overview">Overview</a> •
    <a href="#-features">Features</a> •
    <a href="#-byok--local-ollama">BYOK &amp; Ollama</a> •
    <a href="#-hands-free-voice-commands">Commands</a> •
    <a href="#-installation">Installation</a>
  </p>

</div>

---

## 🌟 Overview

**LiveScript** is a lightweight Tauri v2 + Rust + React desktop overlay that docks cleanly below your MacBook notch (or floats as a top-center pill on Windows, Linux, and external displays), turning live microphone and system/meeting audio into an always-on **Dynamic Island HUD** for real-time transcription and translation.

---

## ✨ Features

- **🏝️ Front-View Dynamic Island HUD:** Positions cleanly below the MacBook hardware camera notch so no controls are ever obscured, with native AppKit click-through hit-testing outside the pill.
- **🎙️ Mic + System Call Audio (`MIC` / `SYS` / `BOTH`):** Captures your microphone alongside WhatsApp, Microsoft Teams, Zoom, FaceTime, Discord, and browser audio (`ScreenCaptureKit` on macOS, WASAPI loopback on Windows, PulseAudio/PipeWire on Linux).
- **🕵️ Smart Call Privacy (macOS):** Allows normal macOS screenshots (`NSWindowSharingReadOnly`) by default, and automatically switches to `NSWindowSharingNone` whenever another app is actively using your microphone (hiding the HUD during calls & screen shares).
- **⚡ On-Device Whisper (`LOCAL`):** Runs `ggml-base.bin` locally on-device with zero audio leaving your machine, paired with optional free Google Translate & Transliteration.
- **🔑 Bring Your Own Key (`API KEY`) & Local Ollama:** Plug in your own API key or local LLM (see below) stored securely in your OS Keychain / Credential Manager.
- **🔊 Language-Matched Text-to-Speech (`▶`):** Reads translated output aloud in the matching system voice with automatic acoustic echo-guard muting.
- **📋 One-Click Export & Copy (`↓` / `⧉`):** Export full session transcripts to `.txt` or copy the latest subtitle to clipboard.

---

## 🔑 BYOK & Local Ollama

LiveScript never locks you into a single provider. Open **API KEY** in the HUD to use any of the following:

| Provider | Key / Input Format | Speech-to-Text | Translation |
| :--- | :--- | :--- | :--- |
| **Local / On-Device** | *(No key required)* | On-device Whisper (`ggml-base.bin`) | Optional Google Translate + offline phrasebook |
| **Ollama (Local LLM)** | Click **Ollama** (auto-detects `http://127.0.0.1:11434`) | On-device Whisper | Any installed Ollama model (e.g. `llama3.2`, `qwen2.5`, `deepseek-r1`) |
| **Groq** | `gsk_...` | `whisper-large-v3-turbo` | Auto-discovered Groq chat model (`openai/gpt-oss-20b` / `/v1/models`) |
| **OpenAI** | `sk-...` | `whisper-1` | Auto-discovered OpenAI model (`gpt-4o-mini` / `/v1/models`) |
| **Anthropic Claude** | `sk-ant-...` | On-device Whisper | `claude-3-5-haiku-latest` (or custom model) |
| **Google Gemini** | `AIza...` | On-device Whisper | `gemini-2.0-flash` (or custom model) |
| **OpenRouter** | `sk-or-...` | On-device Whisper | `openai/gpt-4o-mini` (or any model in **Model (auto)**) |

---

## 🗣️ Hands-Free Voice Commands

| Command | Triggers | Action Executed |
| :--- | :--- | :--- |
| **`"stop"`** | `"pause"`, `"stop translation"` | Pause live transcription & translation |
| **`"continue"`** | `"resume"`, `"start"`, `"continue translation"` | Resume live listening pipeline |
| **`"clear"`** | `"clear screen"`, `"reset"`, `"clear text"` | Clear active subtitles on screen |
| **`"quit"`** | `"exit"`, `"quit app"`, `"close app"` | Terminate background process |

---

## 🌍 Supported Languages

`English (en)` • `Hindi (hi)` • `Spanish (es)` • `French (fr)` • `German (de)` • `Japanese (ja)` • `Chinese (zh)` • `Korean (ko)` • `Italian (it)` • `Portuguese (pt)` • `Russian (ru)` • `Arabic (ar)` + `Auto-Detect`

---

## 📦 Installation

Download the latest **`v1.0.0`** installers from **[GitHub Releases](https://github.com/prathamxeth/LiveScript/releases/tag/v1.0.0)** or the **[LiveScript Website](https://prathamxeth.github.io/LiveScript/)**:

### macOS (Universal `arm64` + `x86_64`, macOS 13.0+)
> [!NOTE]
> LiveScript is free, open-source software distributed **without an Apple Developer ID signature or Apple notarization** (ad-hoc signed in CI).

1. Download `LiveScript_1.0.0_universal.dmg` and verify its SHA-256 hash against the `checksums-macos-15-intel` workflow artifact:
   ```bash
   shasum -a 256 ~/Downloads/LiveScript_1.0.0_universal.dmg
   ```
2. Open the DMG and drag **`LiveScript.app`** into **`Applications`**.
3. **First Launch:** Control-click **`LiveScript.app`** → **Open** → **Open** (on macOS Sequoia 15+, click **Open Anyway** in **System Settings → Privacy & Security**).
4. Grant **Microphone** and **Screen Recording** permissions when prompted.

### Windows (`x64`)
- Download and run `LiveScript_1.0.0_x64-setup.exe` or `LiveScript_1.0.0_x64_en-US.msi`.

### Linux (`x86_64`)
- Download `LiveScript_1.0.0_amd64.deb`, `LiveScript-1.0.0-1.x86_64.rpm`, or `LiveScript_1.0.0_amd64.AppImage`.

---

## 🛠️ Building from Source

```bash
npm install
npm run typecheck
cargo test --manifest-path src-tauri/Cargo.toml
npm run tauri build
```

---

## 📄 License

LiveScript is distributed under the **[MIT License](LICENSE)**.

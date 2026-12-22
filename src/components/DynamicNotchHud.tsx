import { useEffect, useMemo, useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { ConnectingBeamCanvas } from "./ConnectingBeamCanvas";
import {
  AudioInputSource,
  EngineMode,
  NotchGeometry,
  PipelineSnapshot,
  SPOKEN_LANGUAGES,
  TARGET_LANGUAGES,
  isSameLanguage,
  localizedListeningLabel,
  normalizeLocaleCode,
} from "../types/livescript";

const DEFAULT_SNAPSHOT: PipelineSnapshot = {
  engineMode: "localOnDevice",
  audioSource: "combined",
  isPaused: false,
  isMutedForPlayback: false,
  hasGroqKey: false,
  groqKeyMask: null,
  googleTranslationEnabled: false,
  currentTranscript: "",
  translatedTranscript: "",
  detectedLanguageCode: null,
  detectedLanguageName: null,
  sourceLanguageCode: "auto",
  targetLanguageCode: "ja",
  targetLanguageName: "Japanese",
  voiceCommandFeedback: null,
};

function TeleprompterText({
  text,
  variant,
}: {
  text: string;
  variant: "source" | "target";
}) {
  const words = useMemo(() => text.trim().split(/\s+/).filter(Boolean), [text]);
  if (words.length === 0) return null;
  const head = words.slice(0, -1).join(" ");
  const last = words[words.length - 1];

  return (
    <p className={`teleprompter-text ${variant}`}>
      {head && <span className="teleprompter-head">{head} </span>}
      <span className="teleprompter-active">{last}</span>
    </p>
  );
}

export function DynamicNotchHud() {
  const [snapshot, setSnapshot] = useState<PipelineSnapshot>(DEFAULT_SNAPSHOT);
  const [geometry, setGeometry] = useState<NotchGeometry>({
    hasHardwareNotch: false,
    notchWidth: 210,
    notchHeight: 32,
    screenWidth: 1440,
    screenHeight: 900,
    isWaylandGnomeFallback: false,
  });
  const [isDarkMode, setIsDarkMode] = useState<boolean>(() =>
    window.matchMedia?.("(prefers-color-scheme: dark)").matches ?? true
  );
  const [isHovered, setIsHovered] = useState(false);
  const [showTargetPicker, setShowTargetPicker] = useState(false);
  const [showSpokenPicker, setShowSpokenPicker] = useState(false);
  const [showApiKeyModal, setShowApiKeyModal] = useState(false);
  const [apiKeyInput, setApiKeyInput] = useState("");
  const [modelInput, setModelInput] = useState("");
  const [ollamaModels, setOllamaModels] = useState<string[]>([]);
  const [isSpeakingTts, setIsSpeakingTts] = useState(false);
  const [copiedFeedback, setCopiedFeedback] = useState(false);
  const [liveAudioLevel, setLiveAudioLevel] = useState<number>(0);
  const [modelNotice, setModelNotice] = useState<string | null>(null);
  const [isPinned, setIsPinned] = useState(false);
  const [voiceToast, setVoiceToast] = useState<string | null>(null);
  const [ipcError, setIpcError] = useState<string | null>(null);
  const [history, setHistory] = useState<Array<{ source: string; target: string }>>([]);

  const pillRef = useRef<HTMLDivElement | null>(null);
  const hoverTimerRef = useRef<number | null>(null);
  const errorTimerRef = useRef<number | null>(null);
  const prevTranscriptRef = useRef<{ source: string; target: string }>({
    source: "",
    target: "",
  });
  const sourceScrollRef = useRef<HTMLDivElement | null>(null);
  const targetScrollRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const mq = window.matchMedia?.("(prefers-color-scheme: dark)");
    if (!mq) return;
    const handler = (e: MediaQueryListEvent) => setIsDarkMode(e.matches);
    mq.addEventListener("change", handler);
    return () => mq.removeEventListener("change", handler);
  }, []);

  useEffect(() => {
    invoke<PipelineSnapshot>("get_pipeline_state")
      .then(setSnapshot)
      .catch((err) => console.error("[LiveScript] get_pipeline_state failed:", err));
    invoke<NotchGeometry>("get_notch_geometry")
      .then(setGeometry)
      .catch((err) => console.error("[LiveScript] get_notch_geometry failed:", err));

    const unlistenState = listen<PipelineSnapshot>(
      "pipeline-state-changed",
      (event) => {
        setSnapshot(event.payload);
      }
    );
    const unlistenKeyModal = listen("open-api-key-modal", () => {
      setShowApiKeyModal(true);
      setIsHovered(true);
    });
    const unlistenAudioLevel = listen<number>("audio-level", (event) => {
      setLiveAudioLevel(event.payload);
    });
    const unlistenTtsState = listen<boolean>("tts-state-changed", (event) => {
      setIsSpeakingTts(Boolean(event.payload));
    });
    const unlistenModelStatus = listen<{
      status: string;
      model: string;
      message?: string;
    }>("local-model-status", (event) => {
      if (event.payload.status === "downloading") {
        setModelNotice(event.payload.message || `Downloading ${event.payload.model}...`);
      } else if (event.payload.status === "error") {
        setModelNotice(event.payload.message || "Whisper model error");
      } else {
        setModelNotice(null);
      }
    });

    return () => {
      unlistenState.then((fn) => fn());
      unlistenKeyModal.then((fn) => fn());
      unlistenAudioLevel.then((fn) => fn());
      unlistenTtsState.then((fn) => fn());
      unlistenModelStatus.then((fn) => fn());
    };
  }, []);

  useEffect(() => {
    const msg = snapshot.voiceCommandFeedback;
    if (!msg) return;
    setVoiceToast(msg);
    const id = window.setTimeout(() => setVoiceToast(null), 2200);
    return () => window.clearTimeout(id);
  }, [snapshot.voiceCommandFeedback]);

  useEffect(() => {
    const prev = prevTranscriptRef.current;
    const currSrc = snapshot.currentTranscript.trim();
    const currTgt = snapshot.translatedTranscript.trim();

    if (
      prev.source &&
      currSrc &&
      prev.source !== currSrc &&
      !currSrc.toLowerCase().startsWith(prev.source.toLowerCase().slice(0, 12))
    ) {
      setHistory((h) => [...h.slice(-1), { source: prev.source, target: prev.target }]);
    }
    prevTranscriptRef.current = { source: currSrc, target: currTgt };

    if (sourceScrollRef.current) {
      sourceScrollRef.current.scrollTop = sourceScrollRef.current.scrollHeight;
    }
    if (targetScrollRef.current) {
      targetScrollRef.current.scrollTop = targetScrollRef.current.scrollHeight;
    }
  }, [snapshot.currentTranscript, snapshot.translatedTranscript]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        setShowTargetPicker(false);
        setShowSpokenPicker(false);
        setShowApiKeyModal(false);
        setIsPinned(false);
        setIsHovered(false);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const isExpanded =
    isPinned ||
    isHovered ||
    showTargetPicker ||
    showSpokenPicker ||
    showApiKeyModal ||
    snapshot.currentTranscript.length > 0;

  // Report exact pill bounding rect to Rust so clicks outside pass through.
  useEffect(() => {
    const el = pillRef.current;
    if (!el) return;

    const sendBounds = () => {
      const r = el.getBoundingClientRect();
      invoke("update_pill_bounds", {
        bounds: { x: r.left, y: r.top, width: r.width, height: r.height },
      }).catch(() => {});
    };

    sendBounds();
    const rafId = window.requestAnimationFrame(sendBounds);
    const observer = new ResizeObserver(sendBounds);
    observer.observe(el);
    el.addEventListener("transitionend", sendBounds);
    window.addEventListener("resize", sendBounds);
    return () => {
      window.cancelAnimationFrame(rafId);
      observer.disconnect();
      el.removeEventListener("transitionend", sendBounds);
      window.removeEventListener("resize", sendBounds);
    };
  }, [
    isExpanded,
    isPinned,
    showTargetPicker,
    showSpokenPicker,
    showApiKeyModal,
    snapshot.currentTranscript,
    snapshot.translatedTranscript,
    ipcError,
    voiceToast,
    modelNotice,
  ]);

  const handleMouseEnter = () => {
    if (hoverTimerRef.current) {
      window.clearTimeout(hoverTimerRef.current);
      hoverTimerRef.current = null;
    }
    setIsHovered(true);
  };

  const handleMouseLeave = () => {
    if (hoverTimerRef.current) {
      window.clearTimeout(hoverTimerRef.current);
    }
    hoverTimerRef.current = window.setTimeout(() => {
      setIsHovered(false);
      setShowTargetPicker(false);
      setShowSpokenPicker(false);
    }, 450);
  };

  const effectiveInputCode =
    snapshot.detectedLanguageCode ?? snapshot.sourceLanguageCode;
  const sameLang = isSameLanguage(
    effectiveInputCode,
    snapshot.targetLanguageCode
  );
  const isTranslating = snapshot.targetLanguageCode !== "same" && !sameLang;
  const hasValidTranslation =
    isTranslating &&
    snapshot.translatedTranscript.trim().length > 0 &&
    snapshot.translatedTranscript.trim().toLowerCase() !==
      snapshot.currentTranscript.trim().toLowerCase();

  const normalizedTarget = normalizeLocaleCode(snapshot.targetLanguageCode);
  const targetLangObj =
    TARGET_LANGUAGES.find((l) => l.code === normalizedTarget) ??
    TARGET_LANGUAGES[1];

  const spokenLangLabel =
    snapshot.detectedLanguageName ||
    SPOKEN_LANGUAGES.find(
      (l) =>
        l.code.toLowerCase() === snapshot.sourceLanguageCode.toLowerCase()
    )?.name ||
    "Auto-Detect";

  const showError = (err: unknown) => {
    const msg =
      typeof err === "string"
        ? err
        : err instanceof Error
          ? err.message
          : "Operation failed";
    setIpcError(msg);
    if (errorTimerRef.current) {
      window.clearTimeout(errorTimerRef.current);
    }
    errorTimerRef.current = window.setTimeout(() => setIpcError(null), 3500);
  };

  const switchSource = async (source: AudioInputSource) => {
    try {
      const next = await invoke<PipelineSnapshot>("set_audio_source", { source });
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const switchEngine = async (mode: EngineMode) => {
    if (mode === "geminiLive") {
      if (!snapshot.hasGroqKey || snapshot.engineMode === "geminiLive") {
        setShowApiKeyModal((v) => !v);
        return;
      }
      try {
        const next = await invoke<PipelineSnapshot>("set_engine_mode", { mode });
        setSnapshot(next);
        setShowApiKeyModal(true);
      } catch (err) {
        showError(err);
      }
      return;
    }
    try {
      const next = await invoke<PipelineSnapshot>("set_engine_mode", { mode });
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const selectTargetLanguage = async (code: string, name: string) => {
    try {
      const next = await invoke<PipelineSnapshot>("set_languages", {
        sourceCode: snapshot.sourceLanguageCode,
        targetCode: code,
        targetName: name,
      });
      setSnapshot(next);
      setShowTargetPicker(false);
    } catch (err) {
      showError(err);
    }
  };

  const selectSpokenLanguage = async (code: string) => {
    try {
      const next = await invoke<PipelineSnapshot>("set_languages", {
        sourceCode: code,
        targetCode: snapshot.targetLanguageCode,
        targetName: snapshot.targetLanguageName,
      });
      setSnapshot(next);
      setShowSpokenPicker(false);
    } catch (err) {
      showError(err);
    }
  };

  const togglePause = async () => {
    const cmd = snapshot.isPaused ? "resume_pipeline" : "pause_pipeline";
    try {
      const next = await invoke<PipelineSnapshot>(cmd);
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const clearTranscript = async () => {
    try {
      const next = await invoke<PipelineSnapshot>("clear_transcript");
      setHistory([]);
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const canSwapLanguages = snapshot.targetLanguageCode !== "same";

  const swapLanguages = async () => {
    if (!canSwapLanguages) return;
    const oldTargetBase = normalizeLocaleCode(snapshot.targetLanguageCode);
    const oldSourceBase =
      snapshot.sourceLanguageCode === "auto"
        ? normalizeLocaleCode(snapshot.detectedLanguageCode ?? "en")
        : normalizeLocaleCode(snapshot.sourceLanguageCode);
    const nextSpoken =
      SPOKEN_LANGUAGES.find((l) => normalizeLocaleCode(l.code) === oldTargetBase)?.code ??
      oldTargetBase;
    const nextTargetObj = TARGET_LANGUAGES.find(
      (l) => normalizeLocaleCode(l.code) === oldSourceBase
    );
    const nextTargetCode = nextTargetObj?.code ?? oldSourceBase;
    const nextTargetName = nextTargetObj?.name ?? oldSourceBase.toUpperCase();

    try {
      const next = await invoke<PipelineSnapshot>("set_languages", {
        sourceCode: nextSpoken,
        targetCode: nextTargetCode,
        targetName: nextTargetName,
      });
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const exportTranscript = () => {
    const lines = [
      ...history.map((h) => (h.target ? `${h.source}\n→ ${h.target}` : h.source)),
      snapshot.currentTranscript.trim()
        ? hasValidTranslation
          ? `${snapshot.currentTranscript.trim()}\n→ ${snapshot.translatedTranscript.trim()}`
          : snapshot.currentTranscript.trim()
        : "",
    ].filter(Boolean);

    if (lines.length === 0) {
      setVoiceToast("No transcript yet to export");
      window.setTimeout(() => setVoiceToast(null), 1600);
      return;
    }
    const blob = new Blob([lines.join("\n\n")], { type: "text/plain;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = "livescript-transcript.txt";
    a.click();
    URL.revokeObjectURL(url);
  };

  const copyOutput = async () => {
    const text = hasValidTranslation
      ? snapshot.translatedTranscript
      : snapshot.currentTranscript;
    if (!text) {
      setVoiceToast("No transcript yet to copy");
      window.setTimeout(() => setVoiceToast(null), 1600);
      return;
    }
    try {
      await navigator.clipboard.writeText(text);
      setCopiedFeedback(true);
      window.setTimeout(() => setCopiedFeedback(false), 1400);
    } catch {
      // Clipboard unavailable
    }
  };

  const toggleTts = async () => {
    if (isSpeakingTts) {
      try {
        await invoke("stop_speaking");
      } catch (err) {
        showError(err);
      } finally {
        setIsSpeakingTts(false);
      }
      return;
    }
    const text = hasValidTranslation
      ? snapshot.translatedTranscript
      : snapshot.currentTranscript;
    if (!text) {
      setVoiceToast("No transcript yet to speak");
      window.setTimeout(() => setVoiceToast(null), 1600);
      return;
    }

    const voiceCode = hasValidTranslation
      ? normalizedTarget
      : (snapshot.detectedLanguageCode ?? snapshot.sourceLanguageCode);

    setIsSpeakingTts(true);
    try {
      await invoke("speak_text", {
        text,
        languageCode: voiceCode === "auto" ? null : voiceCode,
      });
    } catch (err) {
      setIsSpeakingTts(false);
      showError(err);
    }
  };

  const saveApiKey = async (overrideKey?: string) => {
    const rawKey = (overrideKey ?? apiKeyInput).trim();
    const trimmedModel = modelInput.trim();
    const trimmed =
      overrideKey !== undefined
        ? rawKey
        : rawKey.length > 0 && trimmedModel.length > 0 && !rawKey.includes("|")
          ? `${rawKey}|${trimmedModel}`
          : rawKey;
    try {
      const next = await invoke<PipelineSnapshot>("set_groq_api_key", {
        apiKey: trimmed,
      });
      setSnapshot(next);
      setApiKeyInput("");
      setModelInput("");
      setOllamaModels([]);
      setShowApiKeyModal(false);
      setIpcError(null);
      if (trimmed.length > 0) {
        const updated = await invoke<PipelineSnapshot>("set_engine_mode", {
          mode: "geminiLive",
        });
        setSnapshot(updated);
      }
    } catch (err) {
      showError(err);
    }
  };

  const connectOllama = async () => {
    try {
      const models = await invoke<string[]>("list_ollama_models");
      setOllamaModels(models);
      if (models.length > 0) {
        setIpcError(null);
        setVoiceToast(`Ollama ready (${models[0]})`);
        window.setTimeout(() => setVoiceToast(null), 2200);
      }
    } catch (err) {
      setOllamaModels([]);
      showError(err);
    }
  };

  const toggleGoogleTranslation = async () => {
    try {
      const next = await invoke<PipelineSnapshot>(
        "set_google_translation_enabled",
        { enabled: !snapshot.googleTranslationEnabled }
      );
      setSnapshot(next);
    } catch (err) {
      showError(err);
    }
  };

  const audioEnergy =
    liveAudioLevel > 0.02
      ? liveAudioLevel
      : snapshot.currentTranscript.length > 0 && !snapshot.isPaused
        ? 0.42
        : 0.08;

  return (
    <div className={`hud-root ${isDarkMode ? "theme-dark" : "theme-light"}`}>
      <div
        ref={pillRef}
        className={`notch-pill ${isExpanded ? "expanded" : "collapsed"} ${
          geometry.hasHardwareNotch ? "hardware-notch" : "floating-pill"
        }`}
        style={
          geometry.hasHardwareNotch
            ? ({
                "--notch-height": `${Math.max(geometry.notchHeight, 34)}px`,
              } as React.CSSProperties)
            : undefined
        }
        data-tauri-drag-region={geometry.isWaylandGnomeFallback ? true : undefined}
        onMouseEnter={handleMouseEnter}
        onMouseLeave={handleMouseLeave}
        onClick={() => {
          if (!isExpanded) {
            setIsPinned(true);
          }
        }}
      >
        {!isExpanded ? (
          <div className="collapsed-bar">
            <div className="collapsed-side left">
              <span className="lang-label">{spokenLangLabel}</span>
              <span className="status-text">
                {snapshot.isPaused
                  ? "Paused"
                  : snapshot.currentTranscript || "Listening"}
              </span>
            </div>

            <div className="collapsed-beam">
              <ConnectingBeamCanvas
                audioLevel={audioEnergy}
                isSpeaking={
                  !snapshot.isPaused &&
                  (liveAudioLevel > 0.025 || snapshot.currentTranscript.length > 0)
                }
                height={24}
                isDarkMode={isDarkMode}
              />
            </div>

            <div className="collapsed-side right">
              <span className="lang-label accent">
                {isTranslating ? targetLangObj.name : "Original"}
              </span>
              <span className="status-text accent">
                {sameLang
                  ? "Same as Input"
                  : hasValidTranslation
                    ? snapshot.translatedTranscript
                    : localizedListeningLabel(snapshot.targetLanguageCode)}
              </span>
            </div>
          </div>
        ) : (
          <div className="expanded-stack">
            <header
              className="controls-bar"
              data-tauri-drag-region={geometry.isWaylandGnomeFallback ? true : undefined}
            >
              <div className="pill-group">
                {(
                  [
                    ["microphone", "MIC"],
                    ["systemAudio", "SYS"],
                    ["combined", "BOTH"],
                  ] as const
                ).map(([src, label]) => {
                  const isActive =
                    snapshot.audioSource === src ||
                    (src === "combined" && snapshot.audioSource === "adaptive");
                  return (
                    <button
                      key={src}
                      type="button"
                      className={`chip-btn ${isActive ? "selected" : ""}`}
                      onClick={() => switchSource(src)}
                    >
                      {label}
                    </button>
                  );
                })}
              </div>

              <div className="pill-group">
                <button
                  type="button"
                  className={`chip-btn ${
                    snapshot.engineMode === "localOnDevice" && !showApiKeyModal
                      ? "selected"
                      : ""
                  }`}
                  onClick={() => {
                    setShowApiKeyModal(false);
                    void switchEngine("localOnDevice");
                  }}
                  title="Local / On-Device Whisper (Zero Network)"
                >
                  LOCAL
                </button>
                <button
                  type="button"
                  className={`chip-btn ${
                    snapshot.engineMode === "geminiLive" || showApiKeyModal
                      ? "selected"
                      : ""
                  }`}
                  onClick={() => switchEngine("geminiLive")}
                  title="External API Key (Groq gsk_... or OpenAI sk-...)"
                >
                  API KEY
                </button>
              </div>

              <div className="pill-group">
                <span
                  className={`status-dot ${
                    modelNotice
                      ? "downloading"
                      : snapshot.isPaused
                        ? "paused"
                        : liveAudioLevel > 0.02
                          ? "active"
                          : ""
                  }`}
                  title={
                    modelNotice
                      ? modelNotice
                      : snapshot.isPaused
                        ? "Paused"
                        : liveAudioLevel > 0.02
                          ? "Receiving live audio"
                          : "Listening (idle)"
                  }
                />
                <button
                  type="button"
                  className={`chip-btn ${isPinned ? "selected" : ""}`}
                  onClick={() => setIsPinned((p) => !p)}
                  title={isPinned ? "Unpin HUD" : "Pin HUD open"}
                >
                  {isPinned ? "Pinned" : "Pin"}
                </button>
                <button
                  type="button"
                  className="chip-btn"
                  onClick={clearTranscript}
                >
                  Clear
                </button>
                <button
                  type="button"
                  className={`chip-btn ${snapshot.isPaused ? "paused-btn" : ""}`}
                  onClick={togglePause}
                >
                  {snapshot.isPaused ? "Continue" : "Pause"}
                </button>
                <button
                  type="button"
                  className="chip-btn target-pill"
                  onClick={() => {
                    setShowTargetPicker((v) => !v);
                    setShowSpokenPicker(false);
                  }}
                >
                  {isTranslating
                    ? `${targetLangObj.flag} ${targetLangObj.name}`
                    : "⚡ Original"}
                </button>
              </div>
            </header>

            {showSpokenPicker && (
              <div className="language-strip">
                {SPOKEN_LANGUAGES.map((lang) => {
                  const selected =
                    snapshot.sourceLanguageCode.toLowerCase() ===
                    lang.code.toLowerCase();
                  return (
                    <button
                      key={lang.code}
                      type="button"
                      className={`lang-chip ${selected ? "selected" : ""}`}
                      onClick={() => selectSpokenLanguage(lang.code)}
                    >
                      <span>{lang.flag}</span>
                      <span>{lang.name}</span>
                    </button>
                  );
                })}
              </div>
            )}

            {showTargetPicker && (
              <div className="language-strip">
                {TARGET_LANGUAGES.map((lang) => {
                  const sameAsInput = isSameLanguage(
                    effectiveInputCode,
                    lang.code
                  );
                  const selected =
                    normalizedTarget === lang.code && !sameAsInput;
                  return (
                    <button
                      key={lang.code}
                      type="button"
                      disabled={sameAsInput}
                      className={`lang-chip ${selected ? "selected" : ""} ${
                        sameAsInput ? "disabled" : ""
                      }`}
                      onClick={() => selectTargetLanguage(lang.code, lang.name)}
                    >
                      <span>{lang.flag}</span>
                      <span>{lang.name}</span>
                    </button>
                  );
                })}
              </div>
            )}

            {showApiKeyModal && (
              <div className="api-key-modal-col">
                <div className="byok-header">
                  <span className="byok-title">Bring Your Own Key (BYOK) &amp; Local Ollama</span>
                  <span className="byok-subtitle">
                    Supports Groq (gsk_…), OpenAI (sk-…), Claude (sk-ant-…), Gemini (AIza…),
                    OpenRouter (sk-or-…), or local Ollama — stored in macOS Keychain.
                  </span>
                </div>
                <div className="api-key-modal">
                  <span className="api-key-label">Key</span>
                  <input
                    type="password"
                    className="api-key-input"
                    placeholder={
                      snapshot.groqKeyMask
                        ? `Saved (${snapshot.groqKeyMask}) — empty to clear`
                        : "gsk_... / sk-... / sk-ant-... / AIza..."
                    }
                    value={apiKeyInput}
                    onChange={(e) => setApiKeyInput(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === "Enter") {
                        e.preventDefault();
                        void saveApiKey();
                      }
                    }}
                  />
                  <input
                    type="text"
                    className="api-key-input"
                    style={{ maxWidth: "120px" }}
                    placeholder="Model (auto)"
                    value={modelInput}
                    onChange={(e) => setModelInput(e.target.value)}
                    title="Optional model ID (e.g. gpt-4o-mini, deepseek/deepseek-chat, claude-3-5-haiku-latest)"
                  />
                  <button
                    type="button"
                    className="chip-btn selected"
                    onClick={() => void saveApiKey()}
                  >
                    Save
                  </button>
                  <button
                    type="button"
                    className="chip-btn"
                    onClick={() => void connectOllama()}
                    title="Detect installed Ollama models at http://127.0.0.1:11434"
                  >
                    Ollama
                  </button>
                  <button
                    type="button"
                    className="chip-btn"
                    onClick={() => setShowApiKeyModal(false)}
                  >
                    Cancel
                  </button>
                </div>
                {ollamaModels.length > 0 && (
                  <div className="language-strip">
                    {ollamaModels.map((m) => (
                      <button
                        key={m}
                        type="button"
                        className="lang-chip"
                        onClick={() => void saveApiKey(`ollama:${m}`)}
                      >
                        🦙 {m}
                      </button>
                    ))}
                  </div>
                )}
                <label className="privacy-toggle-row">
                  <input
                    type="checkbox"
                    checked={snapshot.googleTranslationEnabled}
                    onChange={toggleGoogleTranslation}
                  />
                  <span>
                    Optional Google Translate &amp; Transliteration (free fallback alongside
                    Local Whisper or BYOK)
                  </span>
                </label>
              </div>
            )}

            {ipcError && <div className="error-notice-banner">{ipcError}</div>}

            {voiceToast && <div className="voice-toast-pill">{voiceToast}</div>}

            {modelNotice && (
              <div className="model-notice-banner">{modelNotice}</div>
            )}

            <section className="transcript-block">
              <div className="lang-row">
                <button
                  type="button"
                  className="lang-picker-trigger"
                  onClick={() => {
                    setShowSpokenPicker((v) => !v);
                    setShowTargetPicker(false);
                  }}
                >
                  {spokenLangLabel} ▾
                </button>
                <button
                  type="button"
                  className="swap-lang-btn"
                  disabled={!canSwapLanguages}
                  onClick={swapLanguages}
                  title="Swap spoken and target languages"
                >
                  ⇄
                </button>
              </div>
              <div ref={sourceScrollRef} className="teleprompter-scroll">
                {history.slice(-1).map((item, idx) => (
                  <p key={idx} className="history-line">
                    {item.source}
                  </p>
                ))}
                {snapshot.currentTranscript ? (
                  <TeleprompterText
                    text={snapshot.currentTranscript}
                    variant="source"
                  />
                ) : (
                  <p className="placeholder-text">
                    Listening to incoming speech...
                  </p>
                )}
              </div>
            </section>

            <div className="expanded-beam">
              <ConnectingBeamCanvas
                audioLevel={audioEnergy}
                isSpeaking={
                  !snapshot.isPaused &&
                  (liveAudioLevel > 0.025 || snapshot.currentTranscript.length > 0)
                }
                height={28}
                isDarkMode={isDarkMode}
              />
            </div>

            <section className="output-row">
              <div className="output-text-col">
                <span className="lang-label accent">
                  {isTranslating ? targetLangObj.name : "Original"}
                </span>
                <div ref={targetScrollRef} className="teleprompter-scroll">
                  {isTranslating &&
                    history
                      .slice(-1)
                      .map((item, idx) =>
                        item.target ? (
                          <p key={idx} className="history-line accent">
                            {item.target}
                          </p>
                        ) : null
                      )}
                  {hasValidTranslation ? (
                    <TeleprompterText
                      text={snapshot.translatedTranscript}
                      variant="target"
                    />
                  ) : sameLang ? (
                    <p className="placeholder-text accent">
                      Same as input language (no translation needed)
                    </p>
                  ) : (
                    <p className="placeholder-text accent">
                      {isTranslating
                        ? localizedListeningLabel(snapshot.targetLanguageCode)
                        : "Transcribing live in notch..."}
                    </p>
                  )}
                </div>
              </div>

              <div className="output-actions">
                <button
                  type="button"
                  className="circle-action-btn"
                  onClick={exportTranscript}
                  title="Export transcript (.txt)"
                >
                  ↓
                </button>
                <button
                  type="button"
                  className="circle-action-btn"
                  onClick={copyOutput}
                  title="Copy subtitle"
                >
                  {copiedFeedback ? "✓" : "⧉"}
                </button>
                <button
                  type="button"
                  className="circle-action-btn tts-btn"
                  onClick={toggleTts}
                  title={isSpeakingTts ? "Stop speech" : "Speak translation"}
                >
                  {isSpeakingTts ? "⏸" : "▶"}
                </button>
              </div>
            </section>
          </div>
        )}
      </div>
    </div>
  );
}

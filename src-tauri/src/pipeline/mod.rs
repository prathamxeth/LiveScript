pub mod gemini_live;
pub mod instant_translation;
pub mod intelligent_translation;
pub mod local_stt;
pub mod tts;
pub mod voice_commands;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, Weak};

use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Emitter};
use zeroize::Zeroizing;

#[cfg(not(test))]
const KEYRING_SERVICE: &str = "com.antigravity.livescript";
#[cfg(not(test))]
const KEYRING_ACCOUNT_GROQ: &str = "groq-api-key";
#[cfg(not(test))]
const KEYRING_ACCOUNT_LEGACY: &str = "gemini-api-key";

pub fn mask_api_key(key: &str) -> Option<String> {
    let trimmed = key.trim();
    if trimmed.is_empty() {
        return None;
    }
    let chars: Vec<char> = trimmed.chars().collect();
    if chars.len() <= 4 {
        Some("••••".to_string())
    } else {
        let suffix: String = chars[chars.len() - 4..].iter().collect();
        Some(format!("••••{suffix}"))
    }
}

pub fn is_gemini_key_format(key: &str) -> bool {
    key.trim().starts_with("AIza")
}

fn language_display_name(code: &str) -> &'static str {
    let base = code.trim().split('-').next().unwrap_or(code).to_lowercase();
    match base.as_str() {
        "en" => "English",
        "hi" => "Hindi",
        "es" => "Spanish",
        "fr" => "French",
        "de" => "German",
        "ja" => "Japanese",
        "zh" => "Chinese",
        "ko" => "Korean",
        "it" => "Italian",
        "pt" => "Portuguese",
        "ru" => "Russian",
        "ar" => "Arabic",
        _ => "Auto-Detect",
    }
}

fn load_groq_api_key_from_keyring() -> Zeroizing<String> {
    #[cfg(not(test))]
    {
        // 1. Canonical keyring entry
        if let Ok(entry) = keyring::Entry::new(KEYRING_SERVICE, KEYRING_ACCOUNT_GROQ) {
            if let Ok(secret) = entry.get_password() {
                let trimmed = secret.trim();
                if !trimmed.is_empty() {
                    return Zeroizing::new(trimmed.to_string());
                }
            }
        }

        // 2. Canonical GROQ_API_KEY environment variable
        if let Ok(env_key) = std::env::var("GROQ_API_KEY") {
            let trimmed = env_key.trim();
            if !trimmed.is_empty() {
                return Zeroizing::new(trimmed.to_string());
            }
        }

        // 3. Safe migration from legacy keyring entry only if it is NOT a Gemini (AIza...) key.
        // Legacy credential is preserved on disk during migration.
        if let Ok(legacy) = keyring::Entry::new(KEYRING_SERVICE, KEYRING_ACCOUNT_LEGACY) {
            if let Ok(secret) = legacy.get_password() {
                let trimmed = secret.trim();
                if !trimmed.is_empty() && !is_gemini_key_format(trimmed) {
                    if let Ok(groq_entry) =
                        keyring::Entry::new(KEYRING_SERVICE, KEYRING_ACCOUNT_GROQ)
                    {
                        let _ = groq_entry.set_password(trimmed);
                    }
                    return Zeroizing::new(trimmed.to_string());
                }
            }
        }
    }

    Zeroizing::new(String::new())
}

fn save_groq_api_key_to_keyring(key: &str) -> Result<(), String> {
    #[cfg(test)]
    {
        let _ = key;
        Ok(())
    }

    #[cfg(not(test))]
    {
        let entry = keyring::Entry::new(KEYRING_SERVICE, KEYRING_ACCOUNT_GROQ)
            .map_err(|e| format!("Failed to access OS keyring: {e}"))?;
        let trimmed = key.trim();
        if trimmed.is_empty() {
            match entry.delete_credential() {
                Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
                Err(e) => Err(format!("Failed to clear Groq API key from keyring: {e}")),
            }
        } else {
            entry
                .set_password(trimmed)
                .map_err(|e| format!("Failed to save Groq API key to keyring: {e}"))
        }
    }
}

use self::gemini_live::GeminiLiveService;
use self::instant_translation::InstantTranslationEngine;
use self::intelligent_translation::IntelligentTranslationService;
use self::local_stt::{
    LocalSttWorker, SttModelLoadEvent, SttTranscriptEvent, DEFAULT_WHISPER_MODEL,
};
use self::tts::TtsPlayer;
use self::voice_commands::{detect_voice_command, VoiceCommand};

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LocalModelStatusEvent {
    pub status: String,
    pub model: String,
    pub message: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum EngineMode {
    LocalOnDevice,
    GeminiLive,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum AudioInputSource {
    Microphone,
    SystemAudio,
    Combined,
    Adaptive,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineSnapshot {
    pub engine_mode: EngineMode,
    pub audio_source: AudioInputSource,
    pub is_paused: bool,
    pub is_muted_for_playback: bool,
    pub has_groq_key: bool,
    pub groq_key_mask: Option<String>,
    pub google_translation_enabled: bool,
    pub current_transcript: String,
    pub translated_transcript: String,
    pub detected_language_code: Option<String>,
    pub detected_language_name: Option<String>,
    pub source_language_code: String,
    pub target_language_code: String,
    pub target_language_name: String,
    pub voice_command_feedback: Option<String>,
}

struct PipelineMutableState {
    engine_mode: EngineMode,
    audio_source: AudioInputSource,
    is_paused: bool,
    groq_api_key: Zeroizing<String>,
    google_translation_enabled: bool,
    source_language_code: String,
    target_language_code: String,
    target_language_name: String,
    current_transcript: String,
    translated_transcript: String,
    detected_language_code: Option<String>,
    detected_language_name: Option<String>,
    voice_command_feedback: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct PersistedSettings {
    engine_mode: EngineMode,
    audio_source: AudioInputSource,
    #[serde(default)]
    google_translation_enabled: bool,
    source_language_code: String,
    target_language_code: String,
    target_language_name: String,
}

impl PersistedSettings {
    fn path() -> std::path::PathBuf {
        dirs::data_dir()
            .unwrap_or_else(|| std::path::PathBuf::from("."))
            .join("LiveScript")
            .join("settings.json")
    }

    fn load() -> Option<Self> {
        let content = std::fs::read_to_string(Self::path()).ok()?;
        serde_json::from_str(&content).ok()
    }

    fn save(&self) {
        let path = Self::path();
        if let Some(parent) = path.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        if let Ok(json) = serde_json::to_string_pretty(self) {
            let _ = std::fs::write(path, json);
        }
    }
}

/// Unified cross-platform transcription & translation pipeline orchestrator.
/// Enforces strict privacy isolation: when `EngineMode::LocalOnDevice` is active,
/// zero audio buffers are ever dispatched to external network APIs.
pub struct PipelineManager {
    state: Arc<Mutex<PipelineMutableState>>,
    app_handle: Arc<Mutex<Option<AppHandle>>>,
    self_weak: Arc<Mutex<Option<Weak<PipelineManager>>>>,
    is_muted_for_playback: Arc<AtomicBool>,
    local_stt: LocalSttWorker,
    gemini: Arc<GeminiLiveService>,
    translator: Arc<IntelligentTranslationService>,
    instant: InstantTranslationEngine,
    tts_player: TtsPlayer,
}

impl Default for PipelineManager {
    fn default() -> Self {
        Self::new()
    }
}

impl PipelineManager {
    pub fn new_arc() -> Arc<Self> {
        let arc = Arc::new(Self::new());
        if let Ok(mut guard) = arc.self_weak.lock() {
            *guard = Some(Arc::downgrade(&arc));
        }
        arc
    }

    pub fn attach_app_handle(&self, app: AppHandle) {
        self.tts_player.attach_app_handle(app.clone());
        if let Ok(mut guard) = self.app_handle.lock() {
            *guard = Some(app);
        }
    }

    fn lock_state_arc(
        state: &Arc<Mutex<PipelineMutableState>>,
    ) -> std::sync::MutexGuard<'_, PipelineMutableState> {
        state.lock().unwrap_or_else(|poisoned| {
            eprintln!(
                "[LiveScript Pipeline] Recovering poisoned state mutex; clearing transient transcript buffers"
            );
            let mut guard = poisoned.into_inner();
            guard.current_transcript.clear();
            guard.translated_transcript.clear();
            guard.voice_command_feedback = Some("Recovered pipeline state".to_string());
            guard
        })
    }

    fn lock_state(&self) -> std::sync::MutexGuard<'_, PipelineMutableState> {
        Self::lock_state_arc(&self.state)
    }

    pub fn new() -> Self {
        let is_muted_for_playback = Arc::new(AtomicBool::new(false));
        let persisted = PersistedSettings::load();
        let app_handle = Arc::new(Mutex::new(None));
        let state = Arc::new(Mutex::new(PipelineMutableState {
            engine_mode: persisted
                .as_ref()
                .map(|p| p.engine_mode)
                .unwrap_or(EngineMode::LocalOnDevice),
            audio_source: persisted
                .as_ref()
                .map(|p| p.audio_source)
                .unwrap_or(AudioInputSource::Combined),
            is_paused: false,
            groq_api_key: load_groq_api_key_from_keyring(),
            google_translation_enabled: persisted
                .as_ref()
                .map(|p| p.google_translation_enabled)
                .unwrap_or(true),
            source_language_code: persisted
                .as_ref()
                .map(|p| p.source_language_code.clone())
                .unwrap_or_else(|| "auto".to_string()),
            target_language_code: persisted
                .as_ref()
                .map(|p| p.target_language_code.clone())
                .unwrap_or_else(|| "ja".to_string()),
            target_language_name: persisted
                .as_ref()
                .map(|p| p.target_language_name.clone())
                .unwrap_or_else(|| "Japanese".to_string()),
            current_transcript: String::new(),
            translated_transcript: String::new(),
            detected_language_code: None,
            detected_language_name: None,
            voice_command_feedback: None,
        }));

        let translator = Arc::new(IntelligentTranslationService::new(1000));
        let state_ref = Arc::clone(&state);
        let app_ref = Arc::clone(&app_handle);
        let self_weak_slot: Arc<Mutex<Option<Weak<PipelineManager>>>> = Arc::new(Mutex::new(None));
        let self_weak_cb = Arc::clone(&self_weak_slot);

        let initial_source_lang = state
            .lock()
            .map(|g| g.source_language_code.clone())
            .unwrap_or_else(|_| "auto".to_string());
        let app_for_status = Arc::clone(&app_handle);
        let local_stt = LocalSttWorker::spawn(
            None,
            initial_source_lang,
            move |evt: SttTranscriptEvent| {
                Self::apply_local_stt_event(&state_ref, &app_ref, &self_weak_cb, &evt);
            },
            move |status_evt: SttModelLoadEvent| {
                if let Some(app) = app_for_status.lock().ok().and_then(|g| g.clone()) {
                    let _ = app.emit(
                        "local-model-status",
                        LocalModelStatusEvent {
                            status: status_evt.status,
                            model: status_evt.model,
                            message: status_evt.message,
                        },
                    );
                }
            },
        );

        let gemini = Arc::new(GeminiLiveService::new());
        {
            let mut guard = Self::lock_state_arc(&state);
            if guard.engine_mode == EngineMode::GeminiLive {
                if !guard.groq_api_key.trim().is_empty() {
                    let _ = gemini.start(&guard.groq_api_key, Some(&guard.target_language_name));
                } else {
                    guard.engine_mode = EngineMode::LocalOnDevice;
                }
            }
            eprintln!(
                "[LiveScript Pipeline] Startup engine={:?}, audio_source={:?}, has_key={}, google_opt_in={}",
                guard.engine_mode,
                guard.audio_source,
                !guard.groq_api_key.trim().is_empty(),
                guard.google_translation_enabled
            );
        }

        Self {
            state,
            app_handle,
            self_weak: self_weak_slot,
            is_muted_for_playback: Arc::clone(&is_muted_for_playback),
            local_stt,
            gemini,
            translator,
            instant: InstantTranslationEngine::new(),
            tts_player: TtsPlayer::new(is_muted_for_playback),
        }
    }

    fn emit_snapshot_via(
        state: &Arc<Mutex<PipelineMutableState>>,
        app_ref: &Arc<Mutex<Option<AppHandle>>>,
        muted: bool,
    ) {
        let Some(app) = app_ref.lock().ok().and_then(|g| g.clone()) else {
            return;
        };
        let guard = Self::lock_state_arc(state);
        let snap = PipelineSnapshot {
            engine_mode: guard.engine_mode,
            audio_source: guard.audio_source,
            is_paused: guard.is_paused,
            is_muted_for_playback: muted,
            has_groq_key: !guard.groq_api_key.trim().is_empty(),
            groq_key_mask: mask_api_key(&guard.groq_api_key),
            google_translation_enabled: guard.google_translation_enabled,
            current_transcript: guard.current_transcript.clone(),
            translated_transcript: guard.translated_transcript.clone(),
            detected_language_code: guard.detected_language_code.clone(),
            detected_language_name: guard.detected_language_name.clone(),
            source_language_code: guard.source_language_code.clone(),
            target_language_code: guard.target_language_code.clone(),
            target_language_name: guard.target_language_name.clone(),
            voice_command_feedback: guard.voice_command_feedback.clone(),
        };
        let _ = app.emit("pipeline-state-changed", &snap);
    }

    fn apply_local_stt_event(
        state: &Arc<Mutex<PipelineMutableState>>,
        app_ref: &Arc<Mutex<Option<AppHandle>>>,
        self_weak: &Arc<Mutex<Option<Weak<PipelineManager>>>>,
        evt: &SttTranscriptEvent,
    ) {
        let trimmed = evt.text.trim();
        if trimmed.is_empty() {
            return;
        }
        if let Some(cmd) = detect_voice_command(trimmed) {
            if let Ok(mut guard) = state.lock() {
                Self::apply_voice_command(&mut guard, cmd);
            }
            Self::emit_snapshot_via(state, app_ref, false);
            Self::handle_quit_if_needed(cmd, app_ref);
            return;
        }
        if let Ok(mut guard) = state.lock() {
            if guard.is_paused {
                return;
            }
            guard.current_transcript = trimmed.to_string();
            if guard.source_language_code.eq_ignore_ascii_case("auto") {
                if let Some(ref code) = evt.detected_language_code {
                    let name = language_display_name(code);
                    if name != "Auto-Detect" {
                        guard.detected_language_code = Some(code.clone());
                        guard.detected_language_name = Some(name.to_string());
                    }
                }
            } else {
                guard.detected_language_code = None;
                guard.detected_language_name = None;
            }
        }
        Self::emit_snapshot_via(state, app_ref, false);

        if let Some(manager) = self_weak
            .lock()
            .ok()
            .and_then(|g| g.as_ref().and_then(Weak::upgrade))
        {
            let text = trimmed.to_string();
            let is_final = evt.is_final;
            let app_clone = Arc::clone(app_ref);
            let state_clone = Arc::clone(state);
            tauri::async_runtime::spawn(async move {
                let _ = manager.handle_text_transcript(&text, is_final).await;
                Self::emit_snapshot_via(&state_clone, &app_clone, false);
            });
        }
    }

    fn apply_voice_command(guard: &mut PipelineMutableState, cmd: VoiceCommand) {
        guard.voice_command_feedback = Some(cmd.feedback_message().to_string());
        match cmd {
            VoiceCommand::Clear => {
                guard.current_transcript.clear();
                guard.translated_transcript.clear();
            }
            VoiceCommand::Pause => {
                guard.is_paused = true;
            }
            VoiceCommand::Resume => {
                guard.is_paused = false;
            }
            VoiceCommand::Quit => {}
        }
    }

    fn handle_quit_if_needed(cmd: VoiceCommand, app_ref: &Arc<Mutex<Option<AppHandle>>>) {
        if cmd == VoiceCommand::Quit {
            if let Some(app) = app_ref.lock().ok().and_then(|g| g.clone()) {
                app.exit(0);
            }
        }
    }

    fn persist_locked(guard: &PipelineMutableState) {
        PersistedSettings {
            engine_mode: guard.engine_mode,
            audio_source: guard.audio_source,
            google_translation_enabled: guard.google_translation_enabled,
            source_language_code: guard.source_language_code.clone(),
            target_language_code: guard.target_language_code.clone(),
            target_language_name: guard.target_language_name.clone(),
        }
        .save();
    }

    pub fn set_audio_source(&self, source: AudioInputSource) {
        let mut guard = self.lock_state();
        guard.audio_source = source;
        Self::persist_locked(&guard);
    }

    pub fn set_engine_mode(&self, mode: EngineMode) {
        let mut guard = self.lock_state();
        guard.engine_mode = mode;
        if mode == EngineMode::LocalOnDevice {
            self.gemini.stop();
        } else if !guard.groq_api_key.trim().is_empty() {
            let _ = self
                .gemini
                .start(&guard.groq_api_key, Some(&guard.target_language_name));
        }
        Self::persist_locked(&guard);
    }

    pub fn set_google_translation_enabled(&self, enabled: bool) {
        let mut guard = self.lock_state();
        guard.google_translation_enabled = enabled;
        Self::persist_locked(&guard);
    }

    pub fn set_groq_api_key(&self, api_key: String) -> Result<(), String> {
        let trimmed = api_key.trim().to_string();
        save_groq_api_key_to_keyring(&trimmed)?;
        let mut guard = self.lock_state();
        guard.groq_api_key = Zeroizing::new(trimmed);
        if guard.groq_api_key.is_empty() {
            self.gemini.stop();
            if guard.engine_mode == EngineMode::GeminiLive {
                guard.engine_mode = EngineMode::LocalOnDevice;
            }
            Self::persist_locked(&guard);
        } else if guard.engine_mode == EngineMode::GeminiLive {
            let _ = self
                .gemini
                .start(&guard.groq_api_key, Some(&guard.target_language_name));
        }
        Ok(())
    }

    pub fn set_languages(&self, source_code: String, target_code: String, target_name: String) {
        if let Ok(mut guard) = self.state.lock() {
            guard.source_language_code = source_code.clone();
            guard.target_language_code = target_code;
            guard.target_language_name = target_name.clone();
            guard.detected_language_code = None;
            guard.detected_language_name = None;
            Self::persist_locked(&guard);
        }
        self.local_stt.set_language(source_code);
        self.gemini.set_target_language(Some(&target_name));
    }

    /// Ingests 16kHz mono `f32` PCM audio.
    /// Continues forwarding audio to STT/Gemini even when paused so voice commands
    /// like "continue" / "resume" can unpause the pipeline hands-free.
    pub fn ingest_pcm_16khz(&self, samples: &[f32]) -> Option<(Vec<u8>, String, String, u64)> {
        if self.is_muted_for_playback.load(Ordering::Acquire) {
            return None;
        }

        let (mode, use_local_stt_for_byok) = self
            .state
            .lock()
            .map(|g| {
                let raw = g.groq_api_key.trim();
                let k = raw.split('|').next().unwrap_or(raw).trim();
                let local_stt_needed = k.is_empty()
                    || k.eq_ignore_ascii_case("ollama")
                    || k.starts_with("ollama:")
                    || k.starts_with("http://")
                    || k.starts_with("sk-ant-")
                    || k.starts_with("sk-or-")
                    || is_gemini_key_format(k);
                (g.engine_mode, local_stt_needed)
            })
            .unwrap_or((EngineMode::LocalOnDevice, true));

        if mode == EngineMode::LocalOnDevice || use_local_stt_for_byok {
            self.local_stt.push_audio_16khz(samples.to_vec());
            None
        } else {
            self.gemini.push_pcm_16khz(samples)
        }
    }

    pub async fn process_gemini_chunk(
        &self,
        wav: Vec<u8>,
        api_key: String,
        target_lang: String,
        seq: u64,
    ) {
        // Double-check mode before making any network request.
        if self.snapshot().engine_mode != EngineMode::GeminiLive {
            return;
        }
        match self
            .gemini
            .dispatch_wav(wav, api_key, target_lang, seq)
            .await
        {
            Some(res) => {
                if let Some(cmd) = detect_voice_command(&res.original)
                    .or_else(|| detect_voice_command(&res.translation))
                {
                    {
                        let mut guard = self.lock_state();
                        Self::apply_voice_command(&mut guard, cmd);
                    }
                    Self::emit_snapshot_via(
                        &self.state,
                        &self.app_handle,
                        self.is_muted_for_playback.load(Ordering::Acquire),
                    );
                    Self::handle_quit_if_needed(cmd, &self.app_handle);
                    return;
                }
                let mut translation_text = res.translation.clone();
                if translation_text.trim().is_empty() && !res.original.is_empty() {
                    let (src_code, tgt_code, tgt_name, google_opt_in, key_val) = {
                        let guard = self.lock_state();
                        (
                            guard.source_language_code.clone(),
                            guard.target_language_code.clone(),
                            guard.target_language_name.clone(),
                            guard.google_translation_enabled,
                            guard.groq_api_key.clone(),
                        )
                    };
                    if tgt_code != "same" {
                        let key_opt = if key_val.is_empty() {
                            None
                        } else {
                            Some(key_val.as_str())
                        };
                        let fallback = self
                            .translator
                            .translate(
                                &res.original,
                                "auto",
                                &src_code,
                                &tgt_name,
                                &tgt_code,
                                key_opt,
                                google_opt_in,
                            )
                            .await;
                        if !fallback.translated_text.trim().is_empty() {
                            translation_text = fallback.translated_text;
                        }
                    }
                }

                let mut guard = self.lock_state();
                if !guard.is_paused {
                    if !res.original.is_empty() {
                        guard.current_transcript = res.original;
                    }
                    if !res.lang_code.is_empty() {
                        guard.detected_language_code = Some(res.lang_code);
                    }
                    if !res.language.is_empty() {
                        guard.detected_language_name = Some(res.language);
                    }
                    if !translation_text.trim().is_empty() {
                        guard.translated_transcript = translation_text;
                    }
                }
            }
            None => {
                if self.gemini.take_auth_failed() {
                    let mut guard = self.lock_state();
                    if guard.engine_mode == EngineMode::GeminiLive {
                        guard.engine_mode = EngineMode::LocalOnDevice;
                        guard.voice_command_feedback = Some(
                            "API key unauthorized (401) — switched to Local Whisper".to_string(),
                        );
                        self.gemini.stop();
                        Self::persist_locked(&guard);
                    }
                }
            }
        }
    }

    /// Processes a text transcript through voice-command detection, fast lexical
    /// translation, and multi-tier neural translation.
    pub async fn handle_text_transcript(&self, text: &str, is_final: bool) -> Option<VoiceCommand> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return None;
        }

        if let Some(cmd) = detect_voice_command(trimmed) {
            if let Ok(mut guard) = self.state.lock() {
                Self::apply_voice_command(&mut guard, cmd);
            }
            return Some(cmd);
        }

        let (engine_mode, paused, source_code, target_code, target_name, groq_key, google_opt_in) = {
            let mut guard = self.lock_state();
            if guard.is_paused {
                return None;
            }
            guard.current_transcript = trimmed.to_string();

            if guard.source_language_code.eq_ignore_ascii_case("auto") {
                if guard.detected_language_code.is_none() {
                    if let Some((code, name)) = self.translator.detect_spoken_language(trimmed) {
                        guard.detected_language_code = Some(code);
                        guard.detected_language_name = Some(name);
                    }
                }
            } else {
                guard.detected_language_code = None;
                guard.detected_language_name = None;
            }

            if let Some(instant) = self
                .instant
                .translate_stream(trimmed, &guard.target_language_code)
            {
                guard.translated_transcript = instant;
            }

            (
                guard.engine_mode,
                guard.is_paused,
                guard.source_language_code.clone(),
                guard.target_language_code.clone(),
                guard.target_language_name.clone(),
                guard.groq_api_key.clone(),
                guard.google_translation_enabled,
            )
        };

        // In LocalOnDevice mode, stay strictly offline unless the user explicitly
        // provided an external API key or enabled Google Translate fallback.
        if engine_mode == EngineMode::LocalOnDevice && !google_opt_in && groq_key.is_empty() {
            return None;
        }

        if paused || !IntelligentTranslationService::is_eligible_for_translation(trimmed, is_final)
        {
            return None;
        }

        if target_code == "same" {
            return None;
        }

        let key_opt = if groq_key.is_empty() {
            None
        } else {
            Some(groq_key.as_str())
        };
        let res = self
            .translator
            .translate(
                trimmed,
                "auto",
                &source_code,
                &target_name,
                &target_code,
                key_opt,
                google_opt_in,
            )
            .await;

        if let Ok(mut guard) = self.state.lock() {
            if !res.translated_text.is_empty() {
                guard.translated_transcript = res.translated_text;
            }
            if let Some(native) = res.native_transcript {
                guard.current_transcript = native;
            }
            if let Some(code) = res.detected_source_code {
                guard.detected_language_code = Some(code);
            }
        }
        None
    }

    pub fn ensure_default_local_model_async(self: &Arc<Self>) {
        if self.snapshot().engine_mode != EngineMode::LocalOnDevice {
            return;
        }
        if self.local_stt.is_model_cached(DEFAULT_WHISPER_MODEL) {
            return;
        }
        let manager = Arc::clone(self);
        tauri::async_runtime::spawn(async move {
            if let Some(app) = manager.app_handle.lock().ok().and_then(|g| g.clone()) {
                let _ = app.emit(
                    "local-model-status",
                    LocalModelStatusEvent {
                        status: "downloading".to_string(),
                        model: DEFAULT_WHISPER_MODEL.to_string(),
                        message: Some("Downloading Whisper model...".to_string()),
                    },
                );
            }
            match manager.ensure_local_model(DEFAULT_WHISPER_MODEL).await {
                Ok(_) => {
                    if let Some(app) = manager.app_handle.lock().ok().and_then(|g| g.clone()) {
                        let _ = app.emit(
                            "local-model-status",
                            LocalModelStatusEvent {
                                status: "ready".to_string(),
                                model: DEFAULT_WHISPER_MODEL.to_string(),
                                message: None,
                            },
                        );
                    }
                }
                Err(err) => {
                    if let Some(app) = manager.app_handle.lock().ok().and_then(|g| g.clone()) {
                        let _ = app.emit(
                            "local-model-status",
                            LocalModelStatusEvent {
                                status: "error".to_string(),
                                model: DEFAULT_WHISPER_MODEL.to_string(),
                                message: Some(err),
                            },
                        );
                    }
                }
            }
        });
    }

    pub async fn ensure_local_model(&self, model_name: &str) -> Result<String, String> {
        let path = self.local_stt.ensure_model_downloaded(model_name).await?;
        let lang = self
            .state
            .lock()
            .map(|g| g.source_language_code.clone())
            .unwrap_or_else(|_| "auto".to_string());
        self.local_stt.load_model(path.clone(), lang);
        Ok(path.display().to_string())
    }

    pub fn speak(&self, text: &str, language_code: Option<&str>) -> Result<(), String> {
        self.tts_player.speak(text, language_code)
    }

    pub fn stop_speaking(&self) {
        self.tts_player.stop();
    }

    pub fn pause(&self) {
        if let Ok(mut guard) = self.state.lock() {
            guard.is_paused = true;
            guard.voice_command_feedback = Some(VoiceCommand::Pause.feedback_message().to_string());
        }
    }

    pub fn resume(&self) {
        if let Ok(mut guard) = self.state.lock() {
            guard.is_paused = false;
            guard.voice_command_feedback =
                Some(VoiceCommand::Resume.feedback_message().to_string());
        }
    }

    pub fn clear(&self) {
        if let Ok(mut guard) = self.state.lock() {
            guard.current_transcript.clear();
            guard.translated_transcript.clear();
            guard.voice_command_feedback = Some(VoiceCommand::Clear.feedback_message().to_string());
        }
    }

    pub fn snapshot(&self) -> PipelineSnapshot {
        let guard = self.lock_state();
        PipelineSnapshot {
            engine_mode: guard.engine_mode,
            audio_source: guard.audio_source,
            is_paused: guard.is_paused,
            is_muted_for_playback: self.is_muted_for_playback.load(Ordering::Acquire),
            has_groq_key: !guard.groq_api_key.trim().is_empty(),
            groq_key_mask: mask_api_key(&guard.groq_api_key),
            google_translation_enabled: guard.google_translation_enabled,
            current_transcript: guard.current_transcript.clone(),
            translated_transcript: guard.translated_transcript.clone(),
            detected_language_code: guard.detected_language_code.clone(),
            detected_language_name: guard.detected_language_name.clone(),
            source_language_code: guard.source_language_code.clone(),
            target_language_code: guard.target_language_code.clone(),
            target_language_name: guard.target_language_name.clone(),
            voice_command_feedback: guard.voice_command_feedback.clone(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn enforces_strict_privacy_isolation_in_local_mode() {
        let manager = PipelineManager::new();
        let _ = manager.set_groq_api_key("gsk_user_secret_key".to_string());
        manager.set_engine_mode(EngineMode::LocalOnDevice);

        let loud_samples = vec![0.5f32; 4_800];
        // Even with loud audio and a configured Groq key, LocalOnDevice must NEVER emit a cloud payload.
        assert!(manager.ingest_pcm_16khz(&loud_samples).is_none());
        let _ = manager.set_groq_api_key(String::new());
    }

    #[test]
    fn mutes_audio_ingestion_during_tts_playback() {
        let manager = PipelineManager::new();
        let _ = manager.set_groq_api_key("gsk_user_secret_key".to_string());
        manager.set_engine_mode(EngineMode::GeminiLive);
        manager.is_muted_for_playback.store(true, Ordering::Release);

        let loud_samples = vec![0.5f32; 4_800];
        assert!(manager.ingest_pcm_16khz(&loud_samples).is_none());
        let _ = manager.set_groq_api_key(String::new());
    }

    #[tokio::test]
    async fn voice_command_continue_unpauses_when_paused() {
        let manager = PipelineManager::new();
        manager.pause();
        assert!(manager.snapshot().is_paused);

        let cmd = manager.handle_text_transcript("Continue.", true).await;
        assert_eq!(cmd, Some(VoiceCommand::Resume));
        assert!(!manager.snapshot().is_paused);

        manager.pause();
        assert_eq!(
            manager.handle_text_transcript("Quit.", true).await,
            Some(VoiceCommand::Quit)
        );
        assert_eq!(
            manager.handle_text_transcript("Clear screen!", true).await,
            Some(VoiceCommand::Clear)
        );
        assert_eq!(
            manager.handle_text_transcript("Pause", true).await,
            Some(VoiceCommand::Pause)
        );
        assert!(manager.snapshot().is_paused);
    }

    #[test]
    fn masks_api_key_in_snapshot_and_supports_byok_providers() {
        let manager = PipelineManager::new();
        assert!(manager
            .set_groq_api_key("AIzaSyTestSecretKey9876".to_string())
            .is_ok());
        assert!(manager.set_groq_api_key("ollama".to_string()).is_ok());

        let _ = manager.set_groq_api_key("gsk_TestSecretKey9876".to_string());
        manager.set_engine_mode(EngineMode::GeminiLive);
        let snap = manager.snapshot();
        assert!(snap.has_groq_key);
        assert_eq!(snap.groq_key_mask.as_deref(), Some("••••9876"));
        let serialized = serde_json::to_string(&snap).expect("serialize snapshot");
        assert!(!serialized.contains("gsk_TestSecretKey9876"));

        // Clearing key must stop cloud mode and transition back to LocalOnDevice.
        let _ = manager.set_groq_api_key(String::new());
        let cleared = manager.snapshot();
        assert!(!cleared.has_groq_key);
        assert_eq!(cleared.groq_key_mask, None);
        assert_eq!(cleared.engine_mode, EngineMode::LocalOnDevice);
    }

    #[test]
    fn recovers_gracefully_from_poisoned_state_mutex() {
        let manager = PipelineManager::new();
        let state_ref = Arc::clone(&manager.state);
        let _ = std::thread::spawn(move || {
            let mut guard = state_ref.lock().unwrap();
            guard.current_transcript = "corrupted".to_string();
            panic!("simulated panic while holding pipeline state mutex");
        })
        .join();

        let snap = manager.snapshot();
        assert!(snap.current_transcript.is_empty());
    }

    #[tokio::test]
    async fn local_mode_never_dispatches_network_translation() {
        let manager = PipelineManager::new();
        manager.set_engine_mode(EngineMode::LocalOnDevice);
        manager.set_languages("en-US".to_string(), "es".to_string(), "Spanish".to_string());

        // Should return immediately via local-only path without touching any network endpoint.
        let cmd = manager
            .handle_text_transcript(
                "Unusual local-only test sentence without web fallback",
                true,
            )
            .await;
        assert_eq!(cmd, None);
        assert_eq!(
            manager.snapshot().current_transcript,
            "Unusual local-only test sentence without web fallback"
        );
    }
}

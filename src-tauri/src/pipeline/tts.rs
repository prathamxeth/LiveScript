use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use tauri::{AppHandle, Emitter};
use tts::Tts;

struct TtsState {
    engine: Option<Tts>,
    is_speaking: bool,
    current_text: String,
    active_utterance_seq: u64,
}

/// Cross-platform TTS playback manager with atomic echo-guard muting.
/// Guarantees `is_muted_for_playback` is cleared and frontend `"tts-state-changed"`
/// events are emitted on completion, stop, or error.
pub struct TtsPlayer {
    is_muted_for_playback: Arc<AtomicBool>,
    latest_seq: Arc<AtomicU64>,
    state: Arc<Mutex<TtsState>>,
    app_handle: Arc<Mutex<Option<AppHandle>>>,
}

impl TtsPlayer {
    pub fn new(is_muted_for_playback: Arc<AtomicBool>) -> Self {
        let latest_seq = Arc::new(AtomicU64::new(0));
        let engine = Tts::default().ok();
        let app_handle: Arc<Mutex<Option<AppHandle>>> = Arc::new(Mutex::new(None));
        let state = Arc::new(Mutex::new(TtsState {
            engine,
            is_speaking: false,
            current_text: String::new(),
            active_utterance_seq: 0,
        }));

        if let Ok(mut guard) = state.lock() {
            if let Some(ref mut tts) = guard.engine {
                let muted_end = Arc::clone(&is_muted_for_playback);
                let state_end = Arc::clone(&state);
                let seq_end = Arc::clone(&latest_seq);
                let app_end = Arc::clone(&app_handle);
                let _ = tts.on_utterance_end(Some(Box::new(move |_| {
                    Self::clear_if_current(&muted_end, &state_end, &seq_end, &app_end);
                })));

                let muted_stop = Arc::clone(&is_muted_for_playback);
                let state_stop = Arc::clone(&state);
                let seq_stop = Arc::clone(&latest_seq);
                let app_stop = Arc::clone(&app_handle);
                let _ = tts.on_utterance_stop(Some(Box::new(move |_| {
                    Self::clear_if_current(&muted_stop, &state_stop, &seq_stop, &app_stop);
                })));
            }
        }

        Self {
            is_muted_for_playback,
            latest_seq,
            state,
            app_handle,
        }
    }

    pub fn attach_app_handle(&self, app: AppHandle) {
        if let Ok(mut guard) = self.app_handle.lock() {
            *guard = Some(app);
        }
    }

    fn emit_speaking(app_handle: &Arc<Mutex<Option<AppHandle>>>, is_speaking: bool) {
        if let Ok(guard) = app_handle.lock() {
            if let Some(ref app) = *guard {
                let _ = app.emit("tts-state-changed", is_speaking);
            }
        }
    }

    fn clear_if_current(
        muted: &Arc<AtomicBool>,
        state: &Arc<Mutex<TtsState>>,
        latest_seq: &Arc<AtomicU64>,
        app_handle: &Arc<Mutex<Option<AppHandle>>>,
    ) {
        let cleared = match state.lock() {
            Ok(mut guard) => {
                if guard.active_utterance_seq == latest_seq.load(Ordering::Acquire) {
                    guard.is_speaking = false;
                    guard.current_text.clear();
                    muted.store(false, Ordering::Release);
                    true
                } else {
                    false
                }
            }
            Err(poisoned) => {
                let mut guard = poisoned.into_inner();
                guard.is_speaking = false;
                guard.current_text.clear();
                muted.store(false, Ordering::Release);
                true
            }
        };
        if cleared {
            Self::emit_speaking(app_handle, false);
        }
    }

    pub fn is_speaking(&self) -> bool {
        self.state.lock().map(|g| g.is_speaking).unwrap_or(false)
    }

    pub fn speak(&self, text: &str, language_code: Option<&str>) -> Result<(), String> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            Self::emit_speaking(&self.app_handle, false);
            return Err("Cannot speak empty text".to_string());
        }

        let seq = self.latest_seq.fetch_add(1, Ordering::AcqRel) + 1;
        let mut guard = self.state.lock().unwrap_or_else(|p| {
            let mut g = p.into_inner();
            g.is_speaking = false;
            g.current_text.clear();
            g
        });

        if guard.engine.is_none() {
            self.is_muted_for_playback.store(false, Ordering::Release);
            Self::emit_speaking(&self.app_handle, false);
            return Err("System TTS engine unavailable".to_string());
        }

        // Atomically mute mic ingestion before starting synthesis.
        self.is_muted_for_playback.store(true, Ordering::Release);
        guard.active_utterance_seq = seq;
        guard.is_speaking = true;
        guard.current_text = trimmed.to_string();

        if let Some(ref mut tts) = guard.engine {
            if let Some(lang) = language_code.map(str::trim).filter(|l| !l.is_empty()) {
                let target_base = lang.split(['-', '_']).next().unwrap_or(lang).to_lowercase();
                if let Ok(voices) = tts.voices() {
                    let matched = voices
                        .iter()
                        .find(|v| v.language().to_string().eq_ignore_ascii_case(lang))
                        .or_else(|| {
                            voices.iter().find(|v| {
                                let v_lang = v.language().to_string().to_lowercase();
                                v_lang == target_base
                                    || v_lang.starts_with(&format!("{target_base}-"))
                                    || v_lang.starts_with(&format!("{target_base}_"))
                            })
                        });
                    if let Some(voice) = matched {
                        let _ = tts.set_voice(voice);
                    }
                }
            }

            if let Err(err) = tts.speak(trimmed, true) {
                // Guarantee unmute and UI reset on synchronous synthesis error.
                guard.is_speaking = false;
                guard.current_text.clear();
                self.is_muted_for_playback.store(false, Ordering::Release);
                Self::emit_speaking(&self.app_handle, false);
                return Err(format!("TTS speak failed: {err}"));
            }
        }

        Self::emit_speaking(&self.app_handle, true);
        Ok(())
    }

    pub fn stop(&self) {
        self.latest_seq.fetch_add(1, Ordering::AcqRel);
        match self.state.lock() {
            Ok(mut guard) => {
                if let Some(ref mut tts) = guard.engine {
                    let _ = tts.stop();
                }
                guard.is_speaking = false;
                guard.current_text.clear();
            }
            Err(poisoned) => {
                let mut guard = poisoned.into_inner();
                guard.is_speaking = false;
                guard.current_text.clear();
            }
        }
        self.is_muted_for_playback.store(false, Ordering::Release);
        Self::emit_speaking(&self.app_handle, false);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn guarantees_unmute_on_empty_or_error_and_stop() {
        let muted = Arc::new(AtomicBool::new(false));
        let player = TtsPlayer::new(Arc::clone(&muted));

        assert!(player.speak("   ", None).is_err());
        assert!(!muted.load(Ordering::Acquire));

        muted.store(true, Ordering::Release);
        player.stop();
        assert!(!muted.load(Ordering::Acquire));
        assert!(!player.is_speaking());
    }
}

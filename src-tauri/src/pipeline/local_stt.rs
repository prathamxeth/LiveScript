use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, SyncSender};
use std::sync::Arc;
use std::time::{Duration, Instant};

use reqwest::redirect::Policy;
use reqwest::Client;
use sha2::{Digest, Sha256};
use whisper_rs::{
    FullParams, SamplingStrategy, WhisperContext, WhisperContextParameters, WhisperState,
};
use zeroize::Zeroize;

pub const DEFAULT_WHISPER_MODEL: &str = "ggml-base.bin";
pub const STT_CHANNEL_CAPACITY: usize = 64;
pub const DEFAULT_WHISPER_MODEL_SHA256: &str =
    "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe";
const MAX_MODEL_DOWNLOAD_BYTES: u64 = 200 * 1024 * 1024;
pub const SPEECH_RMS_THRESHOLD: f32 = 0.0015;
pub const MIN_WHISPER_SAMPLES: usize = 20_000; // 1.25s at 16 kHz
pub const MAX_WHISPER_SAMPLES: usize = 56_000; // 3.50s at 16 kHz
const PAUSE_FLUSH_MS: u128 = 350;

const HF_WHISPER_BASE_URL: &str = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main";

#[derive(Debug, Clone)]
pub struct SttTranscriptEvent {
    pub text: String,
    pub is_final: bool,
    pub detected_language_code: Option<String>,
}

#[derive(Debug, Clone)]
pub struct SttModelLoadEvent {
    pub status: String,
    pub model: String,
    pub message: Option<String>,
}

enum SttCommand {
    LoadModel { path: PathBuf, language: String },
    SetLanguage(String),
    AudioChunk(Vec<f32>),
    Flush,
    Shutdown,
}

/// Dedicated background-thread local on-device Whisper STT worker.
/// Zero audio buffers ever leave the device.
pub struct LocalSttWorker {
    tx: SyncSender<SttCommand>,
    models_dir: PathBuf,
}

impl LocalSttWorker {
    pub fn default_models_dir() -> PathBuf {
        dirs::data_dir()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("LiveScript")
            .join("models")
    }

    pub fn models_dir(&self) -> &Path {
        &self.models_dir
    }

    pub fn model_path(&self, model_name: &str) -> PathBuf {
        self.models_dir.join(model_name)
    }

    pub fn is_model_cached(&self, model_name: &str) -> bool {
        let p = self.model_path(model_name);
        p.is_file() && fs::metadata(&p).map(|m| m.len() > 1024).unwrap_or(false)
    }

    pub fn expected_model_sha256(model_name: &str) -> Option<&'static str> {
        match model_name {
            DEFAULT_WHISPER_MODEL => Some(DEFAULT_WHISPER_MODEL_SHA256),
            _ => None,
        }
    }

    /// Computes lowercase hex SHA-256 of a file on disk.
    pub fn compute_file_sha256(path: &Path) -> Result<String, String> {
        let mut file =
            fs::File::open(path).map_err(|e| format!("failed to open file for hashing: {e}"))?;
        let mut hasher = Sha256::new();
        let mut buf = [0u8; 64 * 1024];
        loop {
            let n = file
                .read(&mut buf)
                .map_err(|e| format!("failed reading file for hashing: {e}"))?;
            if n == 0 {
                break;
            }
            hasher.update(&buf[..n]);
        }
        Ok(hex::encode(hasher.finalize()))
    }

    /// Downloads and caches a Whisper GGML model in the OS app data directory if missing,
    /// verifying its SHA-256 checksum before atomically moving it into place.
    pub async fn ensure_model_downloaded(&self, model_name: &str) -> Result<PathBuf, String> {
        let expected_sha = Self::expected_model_sha256(model_name)
            .ok_or_else(|| format!("unsupported Whisper model: {model_name}"))?;

        let target = self.model_path(model_name);
        if self.is_model_cached(model_name) {
            if let Ok(actual) = Self::compute_file_sha256(&target) {
                if actual == expected_sha {
                    return Ok(target);
                }
            }
            let _ = fs::remove_file(&target);
        }

        fs::create_dir_all(&self.models_dir)
            .map_err(|e| format!("failed to create models directory: {e}"))?;

        let url = format!("{HF_WHISPER_BASE_URL}/{model_name}");
        if !url.starts_with("https://") {
            return Err("refusing non-HTTPS model download URL".to_string());
        }

        let client = Client::builder()
            .https_only(true)
            .redirect(Policy::limited(5))
            .connect_timeout(Duration::from_secs(15))
            .timeout(Duration::from_secs(300))
            .build()
            .map_err(|e| format!("failed to create download client: {e}"))?;

        let mut resp = client
            .get(&url)
            .send()
            .await
            .map_err(|e| format!("model download failed: {e}"))?;

        if !resp.status().is_success() {
            return Err(format!("model download HTTP {}", resp.status()));
        }

        if let Some(len) = resp.content_length() {
            if len > MAX_MODEL_DOWNLOAD_BYTES {
                return Err("model download exceeds maximum allowed size".to_string());
            }
        }

        let tmp_path = target.with_extension("tmp");
        let mut file = fs::File::create(&tmp_path)
            .map_err(|e| format!("failed to create temp model file: {e}"))?;
        let mut hasher = Sha256::new();
        let mut total_bytes: u64 = 0;

        while let Some(chunk) = resp
            .chunk()
            .await
            .map_err(|e| format!("model stream error: {e}"))?
        {
            total_bytes = total_bytes.saturating_add(chunk.len() as u64);
            if total_bytes > MAX_MODEL_DOWNLOAD_BYTES {
                drop(file);
                let _ = fs::remove_file(&tmp_path);
                return Err("model stream exceeded maximum allowed size".to_string());
            }
            hasher.update(&chunk);
            if let Err(e) = file.write_all(&chunk) {
                drop(file);
                let _ = fs::remove_file(&tmp_path);
                return Err(format!("failed writing model file: {e}"));
            }
        }
        file.flush()
            .map_err(|e| format!("failed flushing model file: {e}"))?;
        drop(file);

        let actual_sha = hex::encode(hasher.finalize());
        if actual_sha != expected_sha {
            let _ = fs::remove_file(&tmp_path);
            return Err(format!(
                "model SHA-256 mismatch: expected {expected_sha}, got {actual_sha}"
            ));
        }

        fs::rename(&tmp_path, &target)
            .map_err(|e| format!("failed finalizing cached model: {e}"))?;

        Ok(target)
    }

    pub fn spawn<F, S>(
        models_dir: Option<PathBuf>,
        initial_language: String,
        on_transcript: F,
        on_model_status: S,
    ) -> Self
    where
        F: Fn(SttTranscriptEvent) + Send + Sync + 'static,
        S: Fn(SttModelLoadEvent) + Send + Sync + 'static,
    {
        let dir = models_dir.unwrap_or_else(Self::default_models_dir);
        let (tx, rx) = mpsc::sync_channel::<SttCommand>(STT_CHANNEL_CAPACITY);
        let callback = Arc::new(on_transcript);
        let status_cb = Arc::new(on_model_status);

        let default_cached = dir.join(DEFAULT_WHISPER_MODEL);
        let _ = std::thread::Builder::new()
            .name("livescript-local-stt".to_string())
            .spawn(move || {
                // Keep WhisperContext and a single reused WhisperState alive on this thread.
                let mut _ctx: Option<WhisperContext> = None;
                let mut state: Option<WhisperState> = None;

                if default_cached.is_file() {
                    if let Some(p) = default_cached.to_str() {
                        match WhisperContext::new_with_params(
                            p,
                            WhisperContextParameters::default(),
                        ) {
                            Ok(loaded) => match loaded.create_state() {
                                Ok(ws) => {
                                    state = Some(ws);
                                    _ctx = Some(loaded);
                                    eprintln!("[LiveScript STT] Loaded Whisper model: {p}");
                                    status_cb(SttModelLoadEvent {
                                        status: "ready".to_string(),
                                        model: DEFAULT_WHISPER_MODEL.to_string(),
                                        message: None,
                                    });
                                }
                                Err(e) => {
                                    let msg = format!("Failed to initialize Whisper state: {e}");
                                    eprintln!("[LiveScript STT] {msg}");
                                    status_cb(SttModelLoadEvent {
                                        status: "error".to_string(),
                                        model: DEFAULT_WHISPER_MODEL.to_string(),
                                        message: Some(msg),
                                    });
                                }
                            },
                            Err(e) => {
                                let msg = format!("Failed to load Whisper model: {e}");
                                eprintln!("[LiveScript STT] {msg}");
                                status_cb(SttModelLoadEvent {
                                    status: "error".to_string(),
                                    model: DEFAULT_WHISPER_MODEL.to_string(),
                                    message: Some(msg),
                                });
                            }
                        }
                    }
                } else {
                    eprintln!("[LiveScript STT] Default Whisper model not cached yet; waiting for download");
                }

                let mut language = initial_language;
                let mut audio_buf: Vec<f32> = Vec::with_capacity(MAX_WHISPER_SAMPLES);
                let mut speech_active = false;
                let mut last_voice = Instant::now();

                while let Ok(cmd) = rx.recv() {
                    match cmd {
                        SttCommand::LoadModel { path, language: lang } => {
                            language = lang;
                            let model_name = path
                                .file_name()
                                .and_then(|n| n.to_str())
                                .unwrap_or(DEFAULT_WHISPER_MODEL)
                                .to_string();
                            if let Some(p) = path.to_str() {
                                match WhisperContext::new_with_params(
                                    p,
                                    WhisperContextParameters::default(),
                                ) {
                                    Ok(loaded) => match loaded.create_state() {
                                        Ok(ws) => {
                                            state = Some(ws);
                                            _ctx = Some(loaded);
                                            status_cb(SttModelLoadEvent {
                                                status: "ready".to_string(),
                                                model: model_name,
                                                message: None,
                                            });
                                        }
                                        Err(e) => {
                                            state = None;
                                            _ctx = None;
                                            let msg = format!(
                                                "Failed to initialize Whisper state: {e}"
                                            );
                                            eprintln!("[LiveScript STT] {msg}");
                                            status_cb(SttModelLoadEvent {
                                                status: "error".to_string(),
                                                model: model_name,
                                                message: Some(msg),
                                            });
                                        }
                                    },
                                    Err(e) => {
                                        state = None;
                                        _ctx = None;
                                        let msg = format!("Failed to load Whisper model: {e}");
                                        eprintln!("[LiveScript STT] {msg}");
                                        status_cb(SttModelLoadEvent {
                                            status: "error".to_string(),
                                            model: model_name,
                                            message: Some(msg),
                                        });
                                    }
                                }
                            }
                        }
                        SttCommand::SetLanguage(lang) => {
                            language = lang;
                        }
                        SttCommand::AudioChunk(samples) => {
                            if samples.is_empty() {
                                continue;
                            }
                            let is_voice = is_speech_chunk(&samples);
                            let now = Instant::now();

                            if is_voice {
                                speech_active = true;
                                last_voice = now;
                                audio_buf.extend_from_slice(&samples);
                            } else if speech_active {
                                audio_buf.extend_from_slice(&samples);
                            } else {
                                // Silent/ambient buffer while idle: skip completely.
                                continue;
                            }

                            let silence_ms = now.duration_since(last_voice).as_millis();
                            let pause_reached = speech_active && silence_ms >= PAUSE_FLUSH_MS;
                            let max_window_reached = audio_buf.len() >= MAX_WHISPER_SAMPLES;

                            if pause_reached || max_window_reached {
                                let mut segment = std::mem::take(&mut audio_buf);
                                speech_active = false;
                                if is_speech_chunk(&segment) {
                                    let mut padded = pad_for_whisper(segment);
                                    normalize_mic_gain(&mut padded);
                                    if let Some(ref mut ws) = state {
                                        if let Some((text, detected_lang)) =
                                            run_whisper_inference(ws, &padded, &language)
                                        {
                                            eprintln!(
                                                "[LiveScript STT] Emitted transcript (chars={}, is_final={}, lang={:?})",
                                                text.chars().count(),
                                                pause_reached,
                                                detected_lang
                                            );
                                            callback(SttTranscriptEvent {
                                                text,
                                                is_final: pause_reached,
                                                detected_language_code: detected_lang,
                                            });
                                        }
                                    }
                                    padded.zeroize();
                                } else {
                                    segment.zeroize();
                                }
                            }
                        }
                        SttCommand::Flush => {
                            if !audio_buf.is_empty() {
                                let mut segment = std::mem::take(&mut audio_buf);
                                speech_active = false;
                                if is_speech_chunk(&segment) {
                                    let mut padded = pad_for_whisper(segment);
                                    normalize_mic_gain(&mut padded);
                                    if let Some(ref mut ws) = state {
                                        if let Some((text, detected_lang)) =
                                            run_whisper_inference(ws, &padded, &language)
                                        {
                                            callback(SttTranscriptEvent {
                                                text,
                                                is_final: true,
                                                detected_language_code: detected_lang,
                                            });
                                        }
                                    }
                                    padded.zeroize();
                                } else {
                                    segment.zeroize();
                                }
                            }
                        }
                        SttCommand::Shutdown => {
                            audio_buf.zeroize();
                            break;
                        }
                    }
                }
            });

        Self {
            tx,
            models_dir: dir,
        }
    }

    pub fn load_model(&self, path: PathBuf, language: String) {
        let _ = self.tx.send(SttCommand::LoadModel { path, language });
    }

    pub fn set_language(&self, language: String) {
        let _ = self.tx.send(SttCommand::SetLanguage(language));
    }

    pub fn push_audio_16khz(&self, samples: Vec<f32>) {
        if let Err(std::sync::mpsc::TrySendError::Full(SttCommand::AudioChunk(mut dropped))) =
            self.tx.try_send(SttCommand::AudioChunk(samples))
        {
            // Backpressure: drop excess audio frame cleanly and scrub memory.
            dropped.zeroize();
        }
    }

    pub fn flush(&self) {
        let _ = self.tx.try_send(SttCommand::Flush);
    }
}

impl Drop for LocalSttWorker {
    fn drop(&mut self) {
        let _ = self.tx.try_send(SttCommand::Shutdown);
    }
}

pub fn chunk_rms(samples: &[f32]) -> f32 {
    if samples.is_empty() {
        return 0.0;
    }
    let sum_sq: f32 = samples.iter().map(|&s| s * s).sum();
    (sum_sq / samples.len() as f32).sqrt()
}

/// Returns true when the audio buffer exceeds the speech RMS gate.
pub fn is_speech_chunk(samples: &[f32]) -> bool {
    chunk_rms(samples) >= SPEECH_RMS_THRESHOLD
}

/// Gently boosts quiet microphone speech (e.g. MacBook Air internal mic)
/// toward a healthy Whisper input level without clipping.
pub fn normalize_mic_gain(samples: &mut [f32]) {
    let rms = chunk_rms(samples);
    if rms > 0.0 && rms < 0.05 {
        let gain = (0.05 / rms).min(6.0);
        for s in samples.iter_mut() {
            *s = (*s * gain).clamp(-1.0, 1.0);
        }
    }
}

/// Pads short utterances (< 1.25s) with trailing silence so `whisper.cpp` never
/// rejects sub-second commands with `input is too short`.
pub fn pad_for_whisper(mut samples: Vec<f32>) -> Vec<f32> {
    if samples.len() < MIN_WHISPER_SAMPLES {
        samples.resize(MIN_WHISPER_SAMPLES, 0.0);
    }
    samples
}

/// Filters out common Whisper silence/music hallucinations before emitting.
pub fn filter_whisper_hallucinations(raw: &str) -> Option<String> {
    let mut cleaned = raw.trim().to_string();
    if cleaned.is_empty() {
        return None;
    }

    // Strip music symbols and bracketed/parenthesized non-speech tags.
    cleaned = cleaned.replace('♪', " ");
    loop {
        if let (Some(s), Some(e)) = (cleaned.find('['), cleaned.find(']')) {
            if s < e {
                cleaned.replace_range(s..=e, " ");
                continue;
            }
        }
        if let (Some(s), Some(e)) = (cleaned.find('('), cleaned.find(')')) {
            if s < e {
                cleaned.replace_range(s..=e, " ");
                continue;
            }
        }
        break;
    }

    let normalized = cleaned
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .trim()
        .to_string();

    if normalized.is_empty() {
        return None;
    }

    let lower = normalized
        .trim_matches(|c: char| matches!(c, '.' | ',' | '!' | '?' | '"' | '\''))
        .trim()
        .to_lowercase();

    if lower.is_empty()
        || lower == "..."
        || lower == "thank you for watching"
        || lower == "thanks for watching"
        || lower == "please subscribe"
        || lower == "like and subscribe"
        || lower == "you"
        || lower.starts_with("subtitles by")
        || lower.starts_with("captioned by")
        || lower.starts_with("transcribed by")
        || lower.contains("amara.org")
    {
        return None;
    }

    // Reject Whisper repetition loops (e.g. "you you you you" or "the the the")
    let words: Vec<&str> = lower.split_whitespace().collect();
    if words.len() >= 3 {
        let mut run = 1usize;
        for pair in words.windows(2) {
            if pair[0] == pair[1] {
                run += 1;
                if run >= 3 {
                    return None;
                }
            } else {
                run = 1;
            }
        }
    }

    Some(normalized)
}

fn run_whisper_inference(
    state: &mut WhisperState,
    samples: &[f32],
    language: &str,
) -> Option<(String, Option<String>)> {
    let mut params = FullParams::new(SamplingStrategy::Greedy { best_of: 1 });
    params.set_print_special(false);
    params.set_print_progress(false);
    params.set_print_realtime(false);
    params.set_print_timestamps(false);
    params.set_no_speech_thold(0.6);
    params.set_suppress_blank(true);
    params.set_temperature_inc(0.0);
    params.set_single_segment(true);

    let base_lang = language.trim().split('-').next().unwrap_or(language);
    let is_auto = base_lang.is_empty() || base_lang.eq_ignore_ascii_case("auto");
    if is_auto {
        params.set_language(None);
    } else {
        params.set_language(Some(base_lang));
    }

    if let Err(e) = state.full(params, samples) {
        eprintln!("[LiveScript STT] Whisper inference error: {e:?}");
        return None;
    }
    let num_segments = state.full_n_segments().ok()?;
    let mut out = String::new();
    for i in 0..num_segments {
        if let Ok(seg) = state.full_get_segment_text(i) {
            out.push_str(&seg);
        }
    }

    let detected_lang = if is_auto {
        state
            .full_lang_id_from_state()
            .ok()
            .and_then(|id| whisper_rs::get_lang_str(id).map(|s| s.to_string()))
    } else {
        Some(base_lang.to_lowercase())
    };

    let filtered = filter_whisper_hallucinations(&out);
    if filtered.is_none() {
        eprintln!(
            "[LiveScript STT] Whisper produced {num_segments} segments (raw_chars={}, filtered_out=true)",
            out.trim().chars().count()
        );
    }
    filtered.map(|text| (text, detected_lang))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pads_subsecond_utterances_to_at_least_1250ms() {
        // 500ms at 16 kHz = 8,000 samples
        let short_cmd = vec![0.1f32; 8_000];
        let padded = pad_for_whisper(short_cmd);
        assert_eq!(padded.len(), MIN_WHISPER_SAMPLES);
        assert!(padded.len() >= 20_000);
        assert_eq!(padded[7_999], 0.1f32);
        assert_eq!(padded[8_000], 0.0f32);
    }

    #[test]
    fn skips_silence_buffers_via_rms_gate() {
        let silence = vec![0.001f32; 1_600];
        assert!(!is_speech_chunk(&silence));

        let speech = vec![0.05f32; 1_600];
        assert!(is_speech_chunk(&speech));
    }

    #[test]
    fn filters_whisper_hallucinations() {
        assert_eq!(filter_whisper_hallucinations("(Music)"), None);
        assert_eq!(filter_whisper_hallucinations("[Music] ♪"), None);
        assert_eq!(filter_whisper_hallucinations("(upbeat music)"), None);
        assert_eq!(filter_whisper_hallucinations("..."), None);
        assert_eq!(
            filter_whisper_hallucinations("Thank you for watching."),
            None
        );
        assert_eq!(
            filter_whisper_hallucinations("Clear screen!"),
            Some("Clear screen!".to_string())
        );
        assert_eq!(
            filter_whisper_hallucinations("Subtitles by Amara.org"),
            None
        );
        assert_eq!(filter_whisper_hallucinations("you you you you"), None);
    }

    #[test]
    fn verifies_model_sha256_and_rejects_unsupported_models() {
        assert_eq!(
            LocalSttWorker::expected_model_sha256(DEFAULT_WHISPER_MODEL),
            Some(DEFAULT_WHISPER_MODEL_SHA256)
        );
        assert_eq!(LocalSttWorker::expected_model_sha256("../evil.bin"), None);

        let tmp = std::env::temp_dir().join("livescript_sha_test.bin");
        fs::write(&tmp, b"livescript-sha256-test").expect("write temp file");
        let digest = LocalSttWorker::compute_file_sha256(&tmp).expect("hash temp file");
        let _ = fs::remove_file(&tmp);

        let expected = hex::encode(Sha256::digest(b"livescript-sha256-test"));
        assert_eq!(digest, expected);
    }

    #[test]
    fn bounded_channel_backpressure_drops_excess_audio_without_blocking() {
        let (tx, _rx) = mpsc::sync_channel::<SttCommand>(2);
        assert!(tx.try_send(SttCommand::AudioChunk(vec![0.1; 160])).is_ok());
        assert!(tx.try_send(SttCommand::AudioChunk(vec![0.2; 160])).is_ok());
        let res = tx.try_send(SttCommand::AudioChunk(vec![0.3; 160]));
        assert!(matches!(res, Err(mpsc::TrySendError::Full(_))));
    }

    #[test]
    fn zeroizes_transient_audio_buffer() {
        let mut buf = vec![0.42f32; 1_600];
        buf.zeroize();
        assert!(buf.iter().all(|&s| s == 0.0));
    }
}

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use reqwest::multipart::{Form, Part};
use reqwest::redirect::Policy;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use zeroize::{Zeroize, Zeroizing};

const GROQ_TRANSCRIPTION_ENDPOINT: &str = "https://api.groq.com/openai/v1/audio/transcriptions";
const GROQ_CHAT_ENDPOINT: &str = "https://api.groq.com/openai/v1/chat/completions";
const OPENAI_TRANSCRIPTION_ENDPOINT: &str = "https://api.openai.com/v1/audio/transcriptions";
const OPENAI_CHAT_ENDPOINT: &str = "https://api.openai.com/v1/chat/completions";
const MAX_GROQ_RESPONSE_BYTES: usize = 512 * 1024;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct GeminiLiveResult {
    pub original: String,
    pub language: String,
    pub lang_code: String,
    pub translation: String,
    pub sequence_id: u64,
}

struct VadState {
    api_key: Zeroizing<String>,
    target_language: String,
    is_running: bool,
    accumulated_pcm16: Vec<u8>,
    speech_detected: bool,
    last_speech_at: Instant,
    backoff_until: Instant,
}

/// Real-time Gemini audio transcription & translation service.
/// - Passes user API key strictly via the `x-goog-api-key` HTTP header.
/// - Tracks monotonic `sequence_id` to discard stale out-of-order responses.
pub struct GeminiLiveService {
    client: Client,
    state: Mutex<VadState>,
    next_sequence: AtomicU64,
    latest_completed_sequence: AtomicU64,
    auth_failed: AtomicBool,
}

impl Default for GeminiLiveService {
    fn default() -> Self {
        Self::new()
    }
}

impl GeminiLiveService {
    const SAMPLE_RATE: u32 = 16_000;
    const MIN_SPEECH_BYTES: usize = 4_800; // ~0.15s of 16kHz Int16 mono
    const MAX_SPEECH_BYTES: usize = 48_000; // ~1.50s of 16kHz Int16 mono

    pub fn new() -> Self {
        let client = Client::builder()
            .https_only(true)
            .redirect(Policy::none())
            .connect_timeout(Duration::from_secs(5))
            .timeout(Duration::from_secs(7))
            .build()
            .unwrap_or_else(|_| Client::new());

        let now = Instant::now();
        Self {
            client,
            state: Mutex::new(VadState {
                api_key: Zeroizing::new(String::new()),
                target_language: "Spanish".to_string(),
                is_running: false,
                accumulated_pcm16: Vec::with_capacity(Self::MAX_SPEECH_BYTES),
                speech_detected: false,
                last_speech_at: now,
                backoff_until: now,
            }),
            next_sequence: AtomicU64::new(0),
            latest_completed_sequence: AtomicU64::new(0),
            auth_failed: AtomicBool::new(false),
        }
    }

    pub fn take_auth_failed(&self) -> bool {
        self.auth_failed.swap(false, Ordering::AcqRel)
    }

    pub fn start(&self, api_key: &str, target_language: Option<&str>) -> Result<(), &'static str> {
        let trimmed = api_key.trim();
        if trimmed.is_empty() {
            return Err("Gemini API key is required.");
        }
        if let Ok(mut guard) = self.state.lock() {
            guard.api_key = Zeroizing::new(trimmed.to_string());
            if let Some(lang) = target_language {
                guard.target_language = if lang.trim().is_empty() || lang == "same" {
                    "Original".to_string()
                } else {
                    lang.trim().to_string()
                };
            }
            guard.is_running = true;
            guard.accumulated_pcm16.clear();
            guard.speech_detected = false;
            guard.last_speech_at = Instant::now();
        }
        Ok(())
    }

    pub fn stop(&self) {
        if let Ok(mut guard) = self.state.lock() {
            guard.is_running = false;
            guard.api_key = Zeroizing::new(String::new());
            guard.accumulated_pcm16.clear();
            guard.speech_detected = false;
        }
    }

    pub fn set_target_language(&self, target_language: Option<&str>) {
        if let Ok(mut guard) = self.state.lock() {
            guard.target_language = match target_language.map(str::trim) {
                Some(lang) if !lang.is_empty() && lang != "same" => lang.to_string(),
                _ => "Original".to_string(),
            };
        }
    }

    /// Accepts 16kHz mono `f32` PCM samples, performs VAD chunking, and returns a
    /// `(wav_bytes, api_key, target_lang, sequence_id)` tuple when a phrase is ready.
    pub fn push_pcm_16khz(&self, samples: &[f32]) -> Option<(Vec<u8>, String, String, u64)> {
        if samples.is_empty() {
            return None;
        }

        let sum_sq: f32 = samples.iter().map(|&s| s * s).sum();
        let rms = (sum_sq / samples.len() as f32).sqrt();
        let is_voice = rms > 0.002;

        let mut chunk_bytes: Option<(Vec<u8>, String, String)> = None;
        {
            let mut guard = self.state.lock().ok()?;
            if !guard.is_running {
                return None;
            }

            let now = Instant::now();
            if is_voice {
                guard.speech_detected = true;
                guard.last_speech_at = now;
            }

            if is_voice || guard.speech_detected {
                for &s in samples {
                    let clamped = s.clamp(-1.0, 1.0);
                    let i16_sample = (clamped * 32767.0) as i16;
                    guard
                        .accumulated_pcm16
                        .extend_from_slice(&i16_sample.to_le_bytes());
                }
            }

            let buf_len = guard.accumulated_pcm16.len();
            let silence_dur = now.duration_since(guard.last_speech_at);
            let is_phrase_complete = guard.speech_detected
                && buf_len >= Self::MIN_SPEECH_BYTES
                && silence_dur >= Duration::from_millis(160);
            let is_buffer_full = buf_len >= Self::MAX_SPEECH_BYTES;

            if (is_phrase_complete || is_buffer_full) && now >= guard.backoff_until {
                let pcm = std::mem::take(&mut guard.accumulated_pcm16);
                guard.speech_detected = false;
                if pcm.len() >= 3200 && !guard.api_key.is_empty() {
                    chunk_bytes =
                        Some((pcm, (*guard.api_key).clone(), guard.target_language.clone()));
                }
            }
        }

        let (mut pcm, api_key, target_lang) = chunk_bytes?;
        let seq = self.next_sequence.fetch_add(1, Ordering::AcqRel) + 1;
        let wav = create_wav_header(&pcm, Self::SAMPLE_RATE);
        pcm.zeroize();
        Some((wav, api_key, target_lang, seq))
    }

    pub fn build_request(
        &self,
        wav_data: &[u8],
        api_key: &str,
        _target_lang: &str,
    ) -> reqwest::RequestBuilder {
        let raw_key = api_key.trim();
        let clean_key = raw_key.split('|').next().unwrap_or(raw_key).trim();
        let is_openai = clean_key.starts_with("sk-");
        let (stt_endpoint, stt_model) = if is_openai {
            (OPENAI_TRANSCRIPTION_ENDPOINT, "whisper-1")
        } else {
            (GROQ_TRANSCRIPTION_ENDPOINT, "whisper-large-v3-turbo")
        };

        let part = Part::bytes(wav_data.to_vec())
            .file_name("audio.wav")
            .mime_str("audio/wav")
            .unwrap_or_else(|_| Part::bytes(wav_data.to_vec()).file_name("audio.wav"));

        let form = Form::new()
            .part("file", part)
            .text("model", stt_model)
            .text("response_format", "verbose_json");

        self.client
            .post(stt_endpoint)
            .bearer_auth(clean_key)
            .multipart(form)
    }

    async fn translate_with_groq(&self, text: &str, api_key: &str, target_lang: &str) -> String {
        let effective_target = target_lang.trim();
        if effective_target.is_empty()
            || effective_target.eq_ignore_ascii_case("Original")
            || effective_target.eq_ignore_ascii_case("same")
        {
            return String::new();
        }

        let raw_key = api_key.trim();
        let (clean_key, model_override) = match raw_key.split_once('|') {
            Some((k, m)) => (k.trim(), Some(m.trim()).filter(|s| !s.is_empty())),
            None => (raw_key, None),
        };

        let (chat_endpoint, default_model) = if clean_key.starts_with("sk-") {
            (OPENAI_CHAT_ENDPOINT, "gpt-4o-mini")
        } else {
            (GROQ_CHAT_ENDPOINT, "openai/gpt-oss-20b")
        };
        let chat_model = model_override.unwrap_or(default_model);

        let payload = if chat_model.contains("gpt-oss") {
            serde_json::json!({
                "model": chat_model,
                "temperature": 0.0,
                "max_tokens": 256,
                "reasoning_effort": "low",
                "messages": [
                    {
                        "role": "system",
                        "content": format!("Translate the user's speech accurately into {effective_target}. Output ONLY the raw translated text without quotes or markdown.")
                    },
                    {
                        "role": "user",
                        "content": text
                    }
                ]
            })
        } else {
            serde_json::json!({
                "model": chat_model,
                "temperature": 0.0,
                "max_tokens": 256,
                "messages": [
                    {
                        "role": "system",
                        "content": format!("Translate the user's speech accurately into {effective_target}. Output ONLY the raw translated text without quotes or markdown.")
                    },
                    {
                        "role": "user",
                        "content": text
                    }
                ]
            })
        };

        let Ok(resp) = self
            .client
            .post(chat_endpoint)
            .bearer_auth(clean_key)
            .json(&payload)
            .send()
            .await
        else {
            return String::new();
        };

        if !resp.status().is_success() {
            eprintln!(
                "[LiveScript Groq] Translation HTTP status: {}",
                resp.status()
            );
            return String::new();
        }
        let Ok(bytes) = resp.bytes().await else {
            return String::new();
        };
        if bytes.len() > MAX_GROQ_RESPONSE_BYTES {
            return String::new();
        }
        let Ok(json) = serde_json::from_slice::<serde_json::Value>(&bytes) else {
            return String::new();
        };
        json.get("choices")
            .and_then(|c| c.get(0))
            .and_then(|c| c.get("message"))
            .and_then(|m| m.get("content"))
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string()
    }

    /// Dispatches WAV chunk to Groq Whisper API (and Groq Chat translation if needed)
    /// and discards the response if a newer sequence ID has already completed.
    pub async fn dispatch_wav(
        self: &Arc<Self>,
        mut wav_data: Vec<u8>,
        api_key: String,
        target_lang: String,
        sequence_id: u64,
    ) -> Option<GeminiLiveResult> {
        let req = self.build_request(&wav_data, &api_key, &target_lang);
        wav_data.zeroize();
        let resp = req.send().await.ok()?;

        if resp.status().as_u16() == 429 {
            if let Ok(mut guard) = self.state.lock() {
                guard.backoff_until = Instant::now() + Duration::from_secs(20);
            }
            return None;
        }

        if !resp.status().is_success() {
            let status = resp.status();
            eprintln!("[LiveScript Groq] Whisper HTTP error status: {status}");
            if status.as_u16() == 401 || status.as_u16() == 403 {
                self.auth_failed.store(true, Ordering::Release);
            }
            return None;
        }

        if resp
            .content_length()
            .is_some_and(|len| len > MAX_GROQ_RESPONSE_BYTES as u64)
        {
            return None;
        }
        let bytes = resp.bytes().await.ok()?;
        if bytes.len() > MAX_GROQ_RESPONSE_BYTES {
            return None;
        }
        let json: serde_json::Value = serde_json::from_slice(&bytes).ok()?;
        let original = json
            .get("text")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
        if original.is_empty() {
            return None;
        }

        let language = json
            .get("language")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
        let lang_code = groq_language_to_code(&language);

        let translation = self
            .translate_with_groq(&original, &api_key, &target_lang)
            .await;

        if !self.accept_sequence(sequence_id) {
            return None;
        }

        Some(GeminiLiveResult {
            original,
            language,
            lang_code,
            translation,
            sequence_id,
        })
    }

    pub fn accept_sequence(&self, sequence_id: u64) -> bool {
        let mut current = self.latest_completed_sequence.load(Ordering::Acquire);
        loop {
            if sequence_id <= current {
                return false;
            }
            match self.latest_completed_sequence.compare_exchange_weak(
                current,
                sequence_id,
                Ordering::AcqRel,
                Ordering::Acquire,
            ) {
                Ok(_) => return true,
                Err(actual) => current = actual,
            }
        }
    }
}

fn groq_language_to_code(lang: &str) -> String {
    match lang.trim().to_lowercase().as_str() {
        "english" | "en" => "en",
        "hindi" | "hi" => "hi",
        "spanish" | "es" => "es",
        "french" | "fr" => "fr",
        "german" | "de" => "de",
        "japanese" | "ja" => "ja",
        "chinese" | "zh" => "zh",
        "korean" | "ko" => "ko",
        "italian" | "it" => "it",
        "portuguese" | "pt" => "pt",
        "russian" | "ru" => "ru",
        "arabic" | "ar" => "ar",
        other => return other.chars().take(2).collect(),
    }
    .to_string()
}

pub fn create_wav_header(pcm_data: &[u8], sample_rate: u32) -> Vec<u8> {
    let data_len = pcm_data.len() as u32;
    let total_len = data_len + 36;
    let byte_rate = sample_rate * 2;
    let mut out = Vec::with_capacity(44 + pcm_data.len());
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&total_len.to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&sample_rate.to_le_bytes());
    out.extend_from_slice(&byte_rate.to_le_bytes());
    out.extend_from_slice(&2u16.to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data_len.to_le_bytes());
    out.extend_from_slice(pcm_data);
    out
}

pub fn clean_gemini_response(raw: &str) -> String {
    let mut result = raw.trim().to_string();

    if let Some(start) = result.find("<thought>") {
        if let Some(rel_end) = result[start..].find("</thought>") {
            let end = start + rel_end + "</thought>".len();
            result.replace_range(start..end, "");
            result = result.trim().to_string();
        }
    }

    if result.starts_with("```") && result.ends_with("```") && result.len() >= 6 {
        let inner = result
            .trim_start_matches("```")
            .trim_end_matches("```")
            .trim();
        let stripped = inner.strip_prefix("json").unwrap_or(inner).trim();
        result = stripped.to_string();
    }

    result
}

pub fn parse_gemini_json(raw: &str, sequence_id: u64) -> Option<GeminiLiveResult> {
    let cleaned = clean_gemini_response(raw);
    if cleaned.is_empty() {
        return None;
    }

    let val: serde_json::Value = serde_json::from_str(&cleaned).ok().or_else(|| {
        let start = cleaned.find('{')?;
        let end = cleaned.rfind('}')?;
        if start <= end {
            serde_json::from_str(&cleaned[start..=end]).ok()
        } else {
            None
        }
    })?;

    Some(GeminiLiveResult {
        original: val
            .get("original")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string(),
        language: val
            .get("language")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string(),
        lang_code: val
            .get("lang_code")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_lowercase(),
        translation: val
            .get("translation")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string(),
        sequence_id,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uses_header_for_api_key_not_url_query() {
        let svc = GeminiLiveService::new();
        let req = svc
            .build_request(&[0, 1, 2, 3], "secret-user-key", "Japanese")
            .build()
            .expect("request builds");

        assert!(!req.url().as_str().contains("key="));
        assert_eq!(
            req.headers()
                .get("authorization")
                .and_then(|v| v.to_str().ok()),
            Some("Bearer secret-user-key")
        );
    }

    #[test]
    fn discards_stale_sequence_ids_and_handles_malformed_tags() {
        let svc = GeminiLiveService::new();
        assert!(svc.accept_sequence(5));
        assert!(!svc.accept_sequence(3));
        assert!(!svc.accept_sequence(5));
        assert!(svc.accept_sequence(6));

        assert_eq!(
            clean_gemini_response("</thought><thought>"),
            "</thought><thought>"
        );
        assert_eq!(parse_gemini_json("} invalid {", 7), None);
    }
}

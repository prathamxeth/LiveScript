use std::collections::HashMap;
use std::num::NonZeroUsize;
use std::sync::Mutex;
use std::time::Duration;

use lru::LruCache;
use reqwest::redirect::Policy;
use reqwest::Client;
use serde::{Deserialize, Serialize};

const MAX_HTTP_RESPONSE_BYTES: usize = 256 * 1024;

use super::instant_translation::InstantTranslationEngine;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct TranslationResult {
    pub translated_text: String,
    pub detected_source_code: Option<String>,
    pub native_transcript: Option<String>,
}

/// Multi-tier streaming translation and language detection service.
/// Tiers:
/// 1. Thread-safe LRU cache (`lru` crate) with normalized key consistency
/// 2. Optional Google fast web translation (`translate.googleapis.com` / `inputtools.google.com`)
///    — disabled by default; only called when `allow_google_translation` is explicitly enabled
/// 3. Groq Chat REST API (`api.groq.com`) via `Authorization: Bearer` header
/// 4. Local `InstantTranslationEngine` lexical fallback (zero network)
pub struct IntelligentTranslationService {
    cache: Mutex<LruCache<String, TranslationResult>>,
    discovered_models: Mutex<HashMap<String, String>>,
    client: Client,
    local_client: Client,
    instant: InstantTranslationEngine,
    phrases: Vec<(&'static str, &'static str, &'static str)>,
    lexicon: HashMap<&'static str, (&'static str, &'static str)>,
}

impl Default for IntelligentTranslationService {
    fn default() -> Self {
        Self::new(1000)
    }
}

impl IntelligentTranslationService {
    pub fn new(cache_capacity: usize) -> Self {
        let cap = NonZeroUsize::new(cache_capacity.max(1)).expect("non-zero cache size");
        let client = Client::builder()
            .https_only(true)
            .redirect(Policy::none())
            .connect_timeout(Duration::from_secs(4))
            .timeout(Duration::from_secs(6))
            .user_agent("LiveScript/1.0")
            .build()
            .unwrap_or_else(|_| Client::new());

        let local_client = Client::builder()
            .redirect(Policy::none())
            .connect_timeout(Duration::from_secs(2))
            .timeout(Duration::from_secs(12))
            .user_agent("LiveScript/1.0")
            .build()
            .unwrap_or_else(|_| Client::new());

        let phrases = vec![
            // German
            ("wie gehts", "de", "German"),
            ("wie geht es", "de", "German"),
            ("wie geht's", "de", "German"),
            ("guten morgen", "de", "German"),
            ("guten tag", "de", "German"),
            ("guten abend", "de", "German"),
            ("gute nacht", "de", "German"),
            ("auf wiedersehen", "de", "German"),
            ("alles klar", "de", "German"),
            ("alles gut", "de", "German"),
            ("was ist das", "de", "German"),
            ("vielen dank", "de", "German"),
            ("bis bald", "de", "German"),
            // French
            ("bonjour à tous", "fr", "French"),
            ("bonjour a tous", "fr", "French"),
            ("au revoir", "fr", "French"),
            ("s'il vous plaît", "fr", "French"),
            ("s'il vous plait", "fr", "French"),
            ("comment ça va", "fr", "French"),
            ("comment ca va", "fr", "French"),
            ("comment allez-vous", "fr", "French"),
            ("merci beaucoup", "fr", "French"),
            ("bonne nuit", "fr", "French"),
            ("je t'aime", "fr", "French"),
            // Spanish
            ("buenos días", "es", "Spanish"),
            ("buenos dias", "es", "Spanish"),
            ("buenas tardes", "es", "Spanish"),
            ("buenas noches", "es", "Spanish"),
            ("hasta luego", "es", "Spanish"),
            ("hasta pronto", "es", "Spanish"),
            ("hasta mañana", "es", "Spanish"),
            ("por favor", "es", "Spanish"),
            ("de nada", "es", "Spanish"),
            ("cómo estás", "es", "Spanish"),
            ("como estas", "es", "Spanish"),
            ("muchas gracias", "es", "Spanish"),
            // Italian
            ("buon giorno", "it", "Italian"),
            ("buongiorno", "it", "Italian"),
            ("buona sera", "it", "Italian"),
            ("buonasera", "it", "Italian"),
            ("come stai", "it", "Italian"),
            ("grazie mille", "it", "Italian"),
            ("arrivederci", "it", "Italian"),
            // Romanized Hindi
            ("namaste ji", "hi", "Hindi"),
            ("aap kaise ho", "hi", "Hindi"),
            ("aap kaise hain", "hi", "Hindi"),
            ("tum kaise ho", "hi", "Hindi"),
            ("kya haal hai", "hi", "Hindi"),
            ("kya chal raha hai", "hi", "Hindi"),
            ("kya kar rahe ho", "hi", "Hindi"),
            ("kya kar rahi ho", "hi", "Hindi"),
            ("theek hai", "hi", "Hindi"),
            ("koi baat nahi", "hi", "Hindi"),
            // Chinese (Pinyin)
            ("ni hao", "zh", "Chinese"),
            ("xie xie", "zh", "Chinese"),
            ("zai jian", "zh", "Chinese"),
            ("bu ke qi", "zh", "Chinese"),
            ("dui bu qi", "zh", "Chinese"),
            ("mei guan xi", "zh", "Chinese"),
            // Japanese (Romaji)
            ("ohayou gozaimasu", "ja", "Japanese"),
            ("arigatou gozaimasu", "ja", "Japanese"),
            ("arigato gozaimasu", "ja", "Japanese"),
            ("daijoubu desu", "ja", "Japanese"),
            // Portuguese
            ("bom dia", "pt", "Portuguese"),
            ("boa tarde", "pt", "Portuguese"),
            ("boa noite", "pt", "Portuguese"),
            ("tudo bem", "pt", "Portuguese"),
            ("muito obrigado", "pt", "Portuguese"),
            // English
            ("good morning", "en", "English"),
            ("good afternoon", "en", "English"),
            ("good evening", "en", "English"),
            ("good night", "en", "English"),
            ("how are you", "en", "English"),
            ("thank you", "en", "English"),
            ("you are welcome", "en", "English"),
            ("you're welcome", "en", "English"),
        ];

        // NOTE: Intentionally excludes English homographs ("once", "comment", "elf",
        // "null", "teen", "char", "cent", "dos", "tre", "sei", "nove", "han", "sau", "ek", "un")
        // so English sentences are never misclassified.
        let lexicon = HashMap::from([
            // German
            ("eins", ("de", "German")),
            ("zwei", ("de", "German")),
            ("drei", ("de", "German")),
            ("vier", ("de", "German")),
            ("fünf", ("de", "German")),
            ("sechs", ("de", "German")),
            ("sieben", ("de", "German")),
            ("acht", ("de", "German")),
            ("neun", ("de", "German")),
            ("zehn", ("de", "German")),
            ("zwölf", ("de", "German")),
            ("zwanzig", ("de", "German")),
            ("danke", ("de", "German")),
            ("bitte", ("de", "German")),
            ("hallo", ("de", "German")),
            ("tschüss", ("de", "German")),
            ("guten", ("de", "German")),
            ("morgen", ("de", "German")),
            ("abend", ("de", "German")),
            ("nacht", ("de", "German")),
            ("nein", ("de", "German")),
            ("nicht", ("de", "German")),
            ("wiedersehen", ("de", "German")),
            ("wunderbar", ("de", "German")),
            ("entschuldigung", ("de", "German")),
            ("genau", ("de", "German")),
            ("warum", ("de", "German")),
            ("heute", ("de", "German")),
            // French
            ("deux", ("fr", "French")),
            ("trois", ("fr", "French")),
            ("quatre", ("fr", "French")),
            ("cinq", ("fr", "French")),
            ("sept", ("fr", "French")),
            ("huit", ("fr", "French")),
            ("neuf", ("fr", "French")),
            ("dix", ("fr", "French")),
            ("bonjour", ("fr", "French")),
            ("bonsoir", ("fr", "French")),
            ("salut", ("fr", "French")),
            ("merci", ("fr", "French")),
            ("oui", ("fr", "French")),
            ("beaucoup", ("fr", "French")),
            ("pourquoi", ("fr", "French")),
            ("toujours", ("fr", "French")),
            ("maintenant", ("fr", "French")),
            ("bienvenue", ("fr", "French")),
            // Spanish
            ("uno", ("es", "Spanish")),
            ("cuatro", ("es", "Spanish")),
            ("cinco", ("es", "Spanish")),
            ("siete", ("es", "Spanish")),
            ("ocho", ("es", "Spanish")),
            ("nueve", ("es", "Spanish")),
            ("diez", ("es", "Spanish")),
            ("hola", ("es", "Spanish")),
            ("gracias", ("es", "Spanish")),
            ("buenos", ("es", "Spanish")),
            ("buenas", ("es", "Spanish")),
            ("noches", ("es", "Spanish")),
            ("adiós", ("es", "Spanish")),
            ("amigo", ("es", "Spanish")),
            ("amigos", ("es", "Spanish")),
            ("siempre", ("es", "Spanish")),
            ("español", ("es", "Spanish")),
            ("bienvenido", ("es", "Spanish")),
            // Italian
            ("quattro", ("it", "Italian")),
            ("cinque", ("it", "Italian")),
            ("sette", ("it", "Italian")),
            ("otto", ("it", "Italian")),
            ("dieci", ("it", "Italian")),
            ("ciao", ("it", "Italian")),
            ("buongiorno", ("it", "Italian")),
            ("arrivederci", ("it", "Italian")),
            ("prego", ("it", "Italian")),
            ("grazie", ("it", "Italian")),
            ("scusa", ("it", "Italian")),
            // Romanized Hindi
            ("namaste", ("hi", "Hindi")),
            ("namaskar", ("hi", "Hindi")),
            ("shukriya", ("hi", "Hindi")),
            ("dhanyavaad", ("hi", "Hindi")),
            ("dhanyavad", ("hi", "Hindi")),
            ("tum", ("hi", "Hindi")),
            ("aap", ("hi", "Hindi")),
            ("kya", ("hi", "Hindi")),
            ("kaise", ("hi", "Hindi")),
            ("kyun", ("hi", "Hindi")),
            ("kahan", ("hi", "Hindi")),
            ("nahi", ("hi", "Hindi")),
            ("nahin", ("hi", "Hindi")),
            ("theek", ("hi", "Hindi")),
            ("achha", ("hi", "Hindi")),
            ("accha", ("hi", "Hindi")),
            ("bhai", ("hi", "Hindi")),
            ("dost", ("hi", "Hindi")),
            // Japanese (Romaji)
            ("konnichiwa", ("ja", "Japanese")),
            ("konbanwa", ("ja", "Japanese")),
            ("ohayou", ("ja", "Japanese")),
            ("arigatou", ("ja", "Japanese")),
            ("sayonara", ("ja", "Japanese")),
            ("sumimasen", ("ja", "Japanese")),
            ("onegaishimasu", ("ja", "Japanese")),
            ("daijoubu", ("ja", "Japanese")),
            ("kudasai", ("ja", "Japanese")),
            // Chinese (Pinyin)
            ("nihao", ("zh", "Chinese")),
            ("xiexie", ("zh", "Chinese")),
            ("zaijian", ("zh", "Chinese")),
            ("duibuqi", ("zh", "Chinese")),
            ("meiguanxi", ("zh", "Chinese")),
            // Russian (Romanized)
            ("privet", ("ru", "Russian")),
            ("spasibo", ("ru", "Russian")),
            ("dosvidaniya", ("ru", "Russian")),
            ("khorosho", ("ru", "Russian")),
            // Portuguese
            ("obrigado", ("pt", "Portuguese")),
            ("obrigada", ("pt", "Portuguese")),
            ("tchau", ("pt", "Portuguese")),
            ("você", ("pt", "Portuguese")),
            // English distinctive tokens
            ("hello", ("en", "English")),
            ("thanks", ("en", "English")),
            ("welcome", ("en", "English")),
            ("please", ("en", "English")),
            ("goodbye", ("en", "English")),
            ("morning", ("en", "English")),
            ("evening", ("en", "English")),
            ("nothing", ("en", "English")),
            ("everything", ("en", "English")),
            ("because", ("en", "English")),
            ("always", ("en", "English")),
            ("people", ("en", "English")),
            ("friend", ("en", "English")),
            ("beautiful", ("en", "English")),
            ("wonderful", ("en", "English")),
            ("comment", ("en", "English")),
            ("once", ("en", "English")),
            ("the", ("en", "English")),
            ("is", ("en", "English")),
            ("are", ("en", "English")),
            ("this", ("en", "English")),
            ("that", ("en", "English")),
            ("with", ("en", "English")),
            ("for", ("en", "English")),
            ("you", ("en", "English")),
            ("have", ("en", "English")),
            ("from", ("en", "English")),
            ("they", ("en", "English")),
            ("what", ("en", "English")),
            ("when", ("en", "English")),
            ("where", ("en", "English")),
        ]);

        Self {
            cache: Mutex::new(LruCache::new(cap)),
            discovered_models: Mutex::new(HashMap::new()),
            client,
            local_client,
            instant: InstantTranslationEngine::new(),
            phrases,
            lexicon,
        }
    }

    pub fn normalize_language_code(code: &str) -> String {
        let lower = code.trim().to_lowercase();
        if lower.starts_with("zh") {
            if lower.contains("tw") || lower.contains("hant") || lower.contains("hk") {
                return "zh-TW".to_string();
            }
            return "zh-CN".to_string();
        }
        lower.split('-').next().unwrap_or(&lower).to_string()
    }

    fn make_cache_key(target_code: &str, text: &str) -> String {
        format!(
            "{}::{}",
            Self::normalize_language_code(target_code),
            text.trim().to_lowercase()
        )
    }

    pub fn get_cached(&self, text: &str, target_code: &str) -> Option<TranslationResult> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return None;
        }
        let key = Self::make_cache_key(target_code, trimmed);
        self.cache.lock().ok()?.get(&key).cloned()
    }

    fn store_in_cache(&self, target_code: &str, text: &str, result: TranslationResult) {
        let key = Self::make_cache_key(target_code, text);
        if let Ok(mut cache) = self.cache.lock() {
            cache.put(key, result);
        }
    }

    pub fn is_eligible_for_translation(text: &str, is_final: bool) -> bool {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return false;
        }
        if is_final {
            return true;
        }
        let mut words = trimmed.split_whitespace();
        if let Some(first) = words.next() {
            if words.next().is_none() && first.chars().count() < 2 {
                return false;
            }
        }
        true
    }

    /// Direct Unicode scalar script detection (0ms latency).
    pub fn detect_script_directly(text: &str) -> Option<(&'static str, &'static str)> {
        for ch in text.chars() {
            let code = ch as u32;
            match code {
                0x0900..=0x097F => return Some(("hi", "Hindi")),
                0x4E00..=0x9FFF => return Some(("zh", "Chinese")),
                0x3040..=0x30FF => return Some(("ja", "Japanese")),
                0xAC00..=0xD7A3 => return Some(("ko", "Korean")),
                0x0600..=0x06FF => return Some(("ar", "Arabic")),
                0x0400..=0x04FF => return Some(("ru", "Russian")),
                0x0370..=0x03FF => return Some(("el", "Greek")),
                0x0590..=0x05FF => return Some(("he", "Hebrew")),
                0x0E00..=0x0E7F => return Some(("th", "Thai")),
                0x0980..=0x09FF => return Some(("bn", "Bengali")),
                0x0B80..=0x0BFF => return Some(("ta", "Tamil")),
                0x0C00..=0x0C7F => return Some(("te", "Telugu")),
                _ => {}
            }
        }
        None
    }

    fn contains_whole_phrase(haystack_lower: &str, phrase: &str) -> bool {
        let mut search_from = 0;
        while let Some(rel_idx) = haystack_lower[search_from..].find(phrase) {
            let start = search_from + rel_idx;
            let end = start + phrase.len();
            let left_ok = haystack_lower[..start]
                .chars()
                .next_back()
                .is_none_or(|c| !c.is_alphanumeric());
            let right_ok = haystack_lower[end..]
                .chars()
                .next()
                .is_none_or(|c| !c.is_alphanumeric());
            if left_ok && right_ok {
                return true;
            }
            search_from = start + 1;
        }
        false
    }

    pub fn detect_spoken_language(&self, text: &str) -> Option<(String, String)> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return None;
        }

        if let Some((code, name)) = Self::detect_script_directly(trimmed) {
            return Some((code.to_string(), name.to_string()));
        }

        let lower = trimmed.to_lowercase();
        for &(phrase, code, name) in &self.phrases {
            if Self::contains_whole_phrase(&lower, phrase) {
                return Some((code.to_string(), name.to_string()));
            }
        }

        let mut scores: HashMap<&'static str, (&'static str, i32)> = HashMap::new();
        for token in lower.split(|c: char| !c.is_alphanumeric()) {
            if token.is_empty() {
                continue;
            }
            if let Some(&(code, name)) = self.lexicon.get(token) {
                let weight = if code == "en" { 4 } else { 12 };
                scores
                    .entry(code)
                    .and_modify(|entry| entry.1 += weight)
                    .or_insert((name, weight));
            }
        }

        scores
            .into_iter()
            .max_by_key(|(_, (_, score))| *score)
            .map(|(code, (name, _))| (code.to_string(), name.to_string()))
    }

    async fn read_bounded_json(resp: reqwest::Response) -> Option<serde_json::Value> {
        if !resp.status().is_success() {
            return None;
        }
        if resp
            .content_length()
            .is_some_and(|len| len > MAX_HTTP_RESPONSE_BYTES as u64)
        {
            return None;
        }
        let bytes = resp.bytes().await.ok()?;
        if bytes.len() > MAX_HTTP_RESPONSE_BYTES {
            return None;
        }
        serde_json::from_slice(&bytes).ok()
    }

    pub async fn transliterate_to_native_script(
        &self,
        text: &str,
        lang_code: &str,
    ) -> Option<String> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return None;
        }

        if Self::detect_script_directly(trimmed).is_some() {
            return Some(trimmed.to_string());
        }

        let base = lang_code.to_lowercase();
        let base_lang = base.split('-').next().unwrap_or(&base);
        let itc = match base_lang {
            "hi" => "hi-t-i0-und",
            "zh" => "zh-t-i0-pinyin",
            "ar" => "ar-t-i0-und",
            "ru" => "ru-t-i0-und",
            "bn" => "bn-t-i0-und",
            "ta" => "ta-t-i0-und",
            "te" => "te-t-i0-und",
            "mr" => "mr-t-i0-und",
            "gu" => "gu-t-i0-und",
            "pa" => "pa-t-i0-und",
            "ur" => "ur-t-i0-und",
            _ => return None,
        };

        let resp = self
            .client
            .get("https://inputtools.google.com/request")
            .query(&[("text", trimmed), ("itc", itc), ("num", "1")])
            .send()
            .await
            .ok()?;

        let json = Self::read_bounded_json(resp).await?;
        if json.get(0)?.as_str()? != "SUCCESS" {
            return None;
        }
        let native = json.get(1)?.get(0)?.get(1)?.get(0)?.as_str()?.trim();
        if native.is_empty() {
            None
        } else {
            Some(native.to_string())
        }
    }

    pub async fn translate(
        &self,
        text: &str,
        source_language: &str,
        source_code: &str,
        target_language: &str,
        target_code: &str,
        groq_api_key: Option<&str>,
        allow_google_translation: bool,
    ) -> TranslationResult {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return TranslationResult {
                translated_text: String::new(),
                detected_source_code: None,
                native_transcript: None,
            };
        }

        let normalized_target = Self::normalize_language_code(target_code);
        let cache_scope = if allow_google_translation {
            format!("{normalized_target}:g")
        } else {
            normalized_target.clone()
        };
        if let Some(cached) = self.get_cached(trimmed, &cache_scope) {
            return cached;
        }

        let local_match = self.detect_spoken_language(trimmed);
        let resolved_source = if source_code.eq_ignore_ascii_case("auto") || source_code.is_empty()
        {
            local_match
                .as_ref()
                .map(|(c, _)| c.clone())
                .unwrap_or_else(|| "auto".to_string())
        } else {
            Self::normalize_language_code(source_code)
        };

        // Tier 2: Optional Google fast web translation & transliteration (opt-in only)
        if allow_google_translation {
            if let Some((web_text, mut detected)) = self
                .request_fast_web_translation(trimmed, &resolved_source, &normalized_target)
                .await
            {
                if detected.as_deref() == Some("en") || detected.is_none() {
                    if let Some((local_code, _)) = &local_match {
                        detected = Some(local_code.clone());
                    }
                }

                let mut clean = web_text.trim().to_string();
                if resolved_source == "auto" {
                    if let Some(verified) = detected.as_deref() {
                        if verified != "en" && verified != normalized_target {
                            if let Some((refined, _)) = self
                                .request_fast_web_translation(trimmed, verified, &normalized_target)
                                .await
                            {
                                let refined_clean = refined.trim().to_string();
                                if !refined_clean.is_empty() {
                                    clean = refined_clean;
                                }
                            }
                        }
                    }
                }

                if !clean.is_empty() && !clean.eq_ignore_ascii_case(trimmed) {
                    let native = match detected.as_deref() {
                        Some(code) => self.transliterate_to_native_script(trimmed, code).await,
                        None => None,
                    };
                    let res = TranslationResult {
                        translated_text: clean,
                        detected_source_code: detected,
                        native_transcript: native,
                    };
                    self.store_in_cache(&cache_scope, trimmed, res.clone());
                    return res;
                }
            }
        }

        // Tier 3: Groq Chat API (Bearer auth header)
        if let Some(key) = groq_api_key.map(str::trim).filter(|k| !k.is_empty()) {
            if let Some(groq_text) = self
                .request_groq_translation(trimmed, source_language, target_language, key)
                .await
            {
                let clean = groq_text.trim().to_string();
                if !clean.is_empty() && !clean.eq_ignore_ascii_case(trimmed) {
                    let res = TranslationResult {
                        translated_text: clean,
                        detected_source_code: local_match.map(|(c, _)| c),
                        native_transcript: None,
                    };
                    self.store_in_cache(&cache_scope, trimmed, res.clone());
                    return res;
                }
            }
        }

        // Tier 4: Local lexical fallback
        if let Some(local_fallback) = self.instant.translate_stream(trimmed, &normalized_target) {
            if !local_fallback.eq_ignore_ascii_case(trimmed) {
                let res = TranslationResult {
                    translated_text: local_fallback,
                    detected_source_code: local_match.map(|(c, _)| c),
                    native_transcript: None,
                };
                self.store_in_cache(&cache_scope, trimmed, res.clone());
                return res;
            }
        }

        TranslationResult {
            translated_text: String::new(),
            detected_source_code: local_match.map(|(c, _)| c),
            native_transcript: None,
        }
    }

    async fn request_fast_web_translation(
        &self,
        text: &str,
        source_code: &str,
        target_code: &str,
    ) -> Option<(String, Option<String>)> {
        let sl = if source_code.eq_ignore_ascii_case("auto") || source_code.is_empty() {
            "auto".to_string()
        } else {
            Self::normalize_language_code(source_code)
        };

        let resp = self
            .client
            .get("https://translate.googleapis.com/translate_a/single")
            .query(&[
                ("client", "gtx"),
                ("sl", sl.as_str()),
                ("tl", target_code),
                ("dt", "t"),
                ("q", text),
            ])
            .send()
            .await
            .ok()?;

        let json = Self::read_bounded_json(resp).await?;
        let segments = json.get(0)?.as_array()?;
        let mut out = String::new();
        for seg in segments {
            if let Some(part) = seg.get(0).and_then(|v| v.as_str()) {
                out.push_str(part);
            }
        }

        let detected = json
            .get(2)
            .and_then(|v| v.as_str())
            .filter(|s| !s.is_empty())
            .map(|s| s.to_string());

        Some((out.trim().to_string(), detected))
    }

    async fn request_groq_translation(
        &self,
        text: &str,
        source_language: &str,
        target_language: &str,
        api_key: &str,
    ) -> Option<String> {
        let source_prompt =
            if source_language.eq_ignore_ascii_case("auto") || source_language.is_empty() {
                "the user's spoken language"
            } else {
                source_language
            };

        let raw_entry = api_key.trim();
        let (trimmed_key, model_override) = match raw_entry.split_once('|') {
            Some((k, m)) => (
                k.trim(),
                Some(m.trim()).filter(|s| !s.is_empty()),
            ),
            None => (raw_entry, None),
        };
        let prompt = format!(
            "You are an expert real-time translation engine.\n\
             Translate accurately from {source_prompt} into {target_language}.\n\
             Output ONLY the raw translated text without quotes or markdown.\n\n\
             Spoken Text:\n{text}"
        );

        let strip_think = |s: &str| -> String {
            let cleaned = if let Some(end) = s.rfind("</think>") {
                &s[end + "</think>".len()..]
            } else {
                s
            };
            cleaned
                .trim()
                .trim_matches(|c| c == '"' || c == '“' || c == '”')
                .trim()
                .to_string()
        };

        // Local Ollama (http://127.0.0.1:11434)
        if trimmed_key.eq_ignore_ascii_case("ollama")
            || trimmed_key.starts_with("ollama:")
            || trimmed_key.starts_with("http://localhost:11434")
            || trimmed_key.starts_with("http://127.0.0.1:11434")
        {
            let mut model_name = model_override
                .map(|m| m.to_string())
                .or_else(|| {
                    trimmed_key
                        .strip_prefix("ollama:")
                        .map(str::trim)
                        .filter(|m| !m.is_empty())
                        .map(|m| m.to_string())
                });

            if model_name.is_none() {
                if let Ok(tags_resp) = self
                    .local_client
                    .get("http://127.0.0.1:11434/api/tags")
                    .send()
                    .await
                {
                    if let Some(tags_json) = Self::read_bounded_json(tags_resp).await {
                        model_name = tags_json
                            .get("models")
                            .and_then(|m| m.as_array())
                            .and_then(|arr| arr.first())
                            .and_then(|first| first.get("name"))
                            .and_then(|n| n.as_str())
                            .map(|s| s.to_string());
                    }
                }
            }

            let chosen_model = model_name.unwrap_or_else(|| "llama3.2".to_string());
            let body = serde_json::json!({
                "model": chosen_model,
                "stream": false,
                "options": { "temperature": 0.0 },
                "messages": [{ "role": "user", "content": prompt }]
            });
            let resp = self
                .local_client
                .post("http://127.0.0.1:11434/api/chat")
                .json(&body)
                .send()
                .await
                .ok()?;
            let json = Self::read_bounded_json(resp).await?;
            let raw = json
                .get("message")?
                .get("content")?
                .as_str()?;
            return Some(strip_think(raw));
        }

        // Anthropic Claude BYOK (sk-ant-...)
        if trimmed_key.starts_with("sk-ant-") {
            let claude_model = model_override.unwrap_or("claude-3-5-haiku-latest");
            let body = serde_json::json!({
                "model": claude_model,
                "max_tokens": 256,
                "temperature": 0.0,
                "messages": [{ "role": "user", "content": prompt }]
            });
            let resp = self
                .client
                .post("https://api.anthropic.com/v1/messages")
                .header("x-api-key", trimmed_key)
                .header("anthropic-version", "2023-06-01")
                .json(&body)
                .send()
                .await
                .ok()?;
            let json = Self::read_bounded_json(resp).await?;
            let raw = json
                .get("content")?
                .get(0)?
                .get("text")?
                .as_str()?;
            return Some(strip_think(raw));
        }

        // Google Gemini BYOK (AIza...)
        if trimmed_key.starts_with("AIza") {
            let gemini_model = model_override.unwrap_or("gemini-2.0-flash");
            let url = format!(
                "https://generativelanguage.googleapis.com/v1beta/models/{gemini_model}:generateContent"
            );
            let body = serde_json::json!({
                "contents": [{ "parts": [{ "text": prompt }] }],
                "generationConfig": { "temperature": 0.0, "maxOutputTokens": 256 }
            });
            let resp = self
                .client
                .post(&url)
                .header("x-goog-api-key", trimmed_key)
                .json(&body)
                .send()
                .await
                .ok()?;
            let json = Self::read_bounded_json(resp).await?;
            let raw = json
                .get("candidates")?
                .get(0)?
                .get("content")?
                .get("parts")?
                .get(0)?
                .get("text")?
                .as_str()?;
            return Some(strip_think(raw));
        }

        // OpenRouter / OpenAI / Groq (with dynamic /v1/models discovery if no override)
        let (provider_tag, endpoint, models_url, default_model) = if trimmed_key.starts_with("sk-or-") {
            (
                "openrouter",
                "https://openrouter.ai/api/v1/chat/completions",
                Some("https://openrouter.ai/api/v1/models"),
                "openai/gpt-4o-mini",
            )
        } else if trimmed_key.starts_with("sk-") {
            (
                "openai",
                "https://api.openai.com/v1/chat/completions",
                Some("https://api.openai.com/v1/models"),
                "gpt-4o-mini",
            )
        } else {
            (
                "groq",
                "https://api.groq.com/openai/v1/chat/completions",
                Some("https://api.groq.com/openai/v1/models"),
                "openai/gpt-oss-20b",
            )
        };

        let model = if let Some(m) = model_override {
            m.to_string()
        } else {
            self.resolve_openai_compat_model(provider_tag, models_url, trimmed_key, default_model)
                .await
        };

        let is_reasoning = model.contains("gpt-oss") || model.contains("deepseek-r1");
        let body = if is_reasoning && provider_tag == "groq" {
            serde_json::json!({
                "model": model,
                "temperature": 0.0,
                "max_tokens": 256,
                "reasoning_effort": "low",
                "messages": [{ "role": "user", "content": prompt }]
            })
        } else {
            serde_json::json!({
                "model": model,
                "temperature": 0.0,
                "max_tokens": 256,
                "messages": [{ "role": "user", "content": prompt }]
            })
        };

        let resp = self
            .client
            .post(endpoint)
            .bearer_auth(trimmed_key)
            .json(&body)
            .send()
            .await
            .ok()?;

        let json = Self::read_bounded_json(resp).await?;
        let raw = json
            .get("choices")?
            .get(0)?
            .get("message")?
            .get("content")?
            .as_str()?;

        Some(strip_think(raw))
    }

    async fn resolve_openai_compat_model(
        &self,
        provider_tag: &str,
        models_url: Option<&str>,
        api_key: &str,
        fallback: &str,
    ) -> String {
        let cache_key = format!("{provider_tag}:{}", api_key.chars().take(10).collect::<String>());
        if let Ok(guard) = self.discovered_models.lock() {
            if let Some(cached) = guard.get(&cache_key) {
                return cached.clone();
            }
        }

        let mut chosen = fallback.to_string();
        if let Some(url) = models_url {
            if provider_tag == "groq" || provider_tag == "openai" {
                if let Ok(resp) = self.client.get(url).bearer_auth(api_key).send().await {
                    if let Some(json) = Self::read_bounded_json(resp).await {
                        if let Some(arr) = json.get("data").and_then(|d| d.as_array()) {
                            let ids: Vec<&str> = arr
                                .iter()
                                .filter_map(|m| m.get("id").and_then(|v| v.as_str()))
                                .collect();
                            let preferred: &[&str] = if provider_tag == "groq" {
                                &[
                                    "llama-3.3-70b-versatile",
                                    "llama-3.1-8b-instant",
                                    "openai/gpt-oss-20b",
                                    "qwen/qwen3.8-27b",
                                    "openai/gpt-oss-120b",
                                ]
                            } else {
                                &["gpt-4o-mini", "gpt-4.1-mini", "gpt-4o"]
                            };
                            if let Some(hit) = preferred.iter().find(|p| ids.contains(p)) {
                                chosen = (*hit).to_string();
                            } else if let Some(first_chat) = ids.iter().find(|id| {
                                !id.contains("whisper")
                                    && !id.contains("guard")
                                    && !id.contains("orpheus")
                                    && !id.contains("tts")
                                    && !id.contains("embedding")
                            }) {
                                chosen = (*first_chat).to_string();
                            }
                        }
                    }
                }
            }
        }

        if let Ok(mut guard) = self.discovered_models.lock() {
            guard.insert(cache_key, chosen.clone());
        }
        chosen
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn excludes_english_homographs_from_foreign_misdetection() {
        let svc = IntelligentTranslationService::new(16);
        let detected = svc.detect_spoken_language("Once you leave a comment");
        assert_eq!(detected.map(|(c, _)| c), Some("en".to_string()));
        assert_eq!(svc.detect_spoken_language("an elf in null space"), None);
    }

    #[test]
    fn detects_unicode_scripts_and_lru_cache_hits() {
        assert_eq!(
            IntelligentTranslationService::detect_script_directly("नमस्ते"),
            Some(("hi", "Hindi"))
        );
        assert_eq!(
            IntelligentTranslationService::detect_script_directly("おはようございます"),
            Some(("ja", "Japanese"))
        );

        let svc = IntelligentTranslationService::new(2);
        svc.store_in_cache(
            "es",
            "Hello",
            TranslationResult {
                translated_text: "Hola".to_string(),
                detected_source_code: Some("en".to_string()),
                native_transcript: None,
            },
        );
        assert_eq!(
            svc.get_cached("hello", "es-ES").map(|r| r.translated_text),
            Some("Hola".to_string())
        );
    }
}

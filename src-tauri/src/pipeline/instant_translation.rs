use std::collections::HashMap;

/// Ultra-low latency (0-2ms) streaming lexical translation engine.
/// Provides instantaneous sub-millisecond translations while cloud/neural
/// refinement runs asynchronously in parallel.
pub struct InstantTranslationEngine {
    dictionaries: HashMap<&'static str, HashMap<&'static str, &'static str>>,
}

impl Default for InstantTranslationEngine {
    fn default() -> Self {
        Self::new()
    }
}

impl InstantTranslationEngine {
    pub fn new() -> Self {
        let mut dictionaries: HashMap<&'static str, HashMap<&'static str, &'static str>> =
            HashMap::new();

        dictionaries.insert(
            "es",
            HashMap::from([
                ("hello", "hola"),
                ("hi", "hola"),
                ("good morning", "buenos días"),
                ("good afternoon", "buenas tardes"),
                ("good evening", "buenas noches"),
                ("thank you", "gracias"),
                ("thanks", "gracias"),
                ("please", "por favor"),
                ("yes", "sí"),
                ("no", "no"),
                ("welcome", "bienvenido"),
                ("welcome to", "bienvenidos a"),
                ("today", "hoy"),
                ("presentation", "presentación"),
                ("meeting", "reunión"),
                ("how are you", "cómo estás"),
                ("what", "qué"),
                ("how", "cómo"),
                ("why", "por qué"),
                ("when", "cuándo"),
                ("where", "dónde"),
                ("who", "quién"),
                ("this", "esto"),
                ("that", "eso"),
                ("we", "nosotros"),
                ("you", "tú"),
                ("i", "yo"),
                ("they", "ellos"),
                ("are", "están"),
                ("is", "es"),
                ("am", "soy"),
                ("will", "va a"),
                ("can", "puede"),
                ("could", "podría"),
                ("should", "debería"),
                ("have", "tener"),
                ("has", "tiene"),
                ("see", "ver"),
                ("look", "mira"),
                ("listen", "escucha"),
                ("hear", "oye"),
                ("speak", "habla"),
                ("start", "comenzar"),
                ("stop", "detener"),
                ("clear", "limpiar"),
                ("quit", "salir"),
                ("ultra", "ultra"),
                ("fast", "rápido"),
                ("latency", "latencia"),
                ("audio", "audio"),
                ("system", "sistema"),
                ("real time", "tiempo real"),
                ("live", "en vivo"),
                ("translation", "traducción"),
                ("screen", "pantalla"),
                ("microphone", "micrófono"),
                ("sound", "sonido"),
                ("volume", "volumen"),
                ("test", "prueba"),
                ("working", "funcionando"),
                ("works", "funciona"),
                ("perfect", "perfecto"),
                ("great", "genial"),
                ("good", "bueno"),
                ("awesome", "impresionante"),
                ("nice", "agradable"),
                ("ok", "bien"),
                ("okay", "de acuerdo"),
            ]),
        );

        dictionaries.insert(
            "fr",
            HashMap::from([
                ("hello", "bonjour"),
                ("hi", "salut"),
                ("good morning", "bonjour"),
                ("good afternoon", "bon après-midi"),
                ("good evening", "bonsoir"),
                ("thank you", "merci"),
                ("thanks", "merci"),
                ("please", "s'il vous plaît"),
                ("yes", "oui"),
                ("no", "non"),
                ("welcome", "bienvenue"),
                ("welcome to", "bienvenue à"),
                ("today", "aujourd'hui"),
                ("presentation", "présentation"),
                ("meeting", "réunion"),
                ("how are you", "comment allez-vous"),
                ("what", "quoi"),
                ("how", "comment"),
                ("why", "pourquoi"),
                ("real time", "temps réel"),
                ("live", "en direct"),
                ("translation", "traduction"),
                ("fast", "rapide"),
                ("this", "ceci"),
                ("is", "est"),
                ("a", "un"),
                ("test", "test"),
                ("working", "fonctionne"),
                ("great", "super"),
            ]),
        );

        dictionaries.insert(
            "de",
            HashMap::from([
                ("hello", "hallo"),
                ("hi", "hallo"),
                ("good morning", "guten Morgen"),
                ("good evening", "guten Abend"),
                ("thank you", "danke"),
                ("thanks", "danke"),
                ("please", "bitte"),
                ("yes", "ja"),
                ("no", "nein"),
                ("welcome", "willkommen"),
                ("today", "heute"),
                ("presentation", "Präsentation"),
                ("meeting", "Besprechung"),
                ("real time", "Echtzeit"),
                ("live", "live"),
                ("translation", "Übersetzung"),
                ("fast", "schnell"),
                ("this", "dies"),
                ("is", "ist"),
                ("a", "ein"),
                ("test", "Test"),
                ("works", "funktioniert"),
                ("great", "toll"),
            ]),
        );

        dictionaries.insert(
            "hi",
            HashMap::from([
                ("hello", "नमस्ते"),
                ("hi", "नमस्ते"),
                ("good morning", "शुभ प्रभात"),
                ("good evening", "शुभ संध्या"),
                ("thank you", "धन्यवाद"),
                ("thanks", "धन्यवाद"),
                ("please", "कृपया"),
                ("yes", "हाँ"),
                ("no", "नहीं"),
                ("welcome", "स्वागत है"),
                ("today", "आज"),
                ("presentation", "प्रस्तुति"),
                ("meeting", "मीटिंग"),
                ("how are you", "आप कैसे हैं"),
                ("real time", "रीयल-टाइम"),
                ("live", "लाइव"),
                ("translation", "अनुवाद"),
                ("this", "यह"),
                ("is", "है"),
                ("a", "एक"),
                ("test", "परीक्षण"),
                ("working", "काम कर रहा है"),
            ]),
        );

        dictionaries.insert(
            "ja",
            HashMap::from([
                ("hello", "こんにちは"),
                ("hi", "こんにちは"),
                ("good morning", "おはようございます"),
                ("good evening", "こんばんは"),
                ("thank you", "ありがとうございます"),
                ("thanks", "ありがとう"),
                ("please", "お願いします"),
                ("yes", "はい"),
                ("no", "いいえ"),
                ("welcome", "ようこそ"),
                ("today", "今日"),
                ("presentation", "プレゼンテーション"),
                ("meeting", "会議"),
                ("real time", "リアルタイム"),
                ("live", "ライブ"),
                ("translation", "翻訳"),
                ("fast", "高速"),
                ("this", "これ"),
                ("is", "は"),
                ("a", "ひとつの"),
                ("test", "テスト"),
                ("working", "動いています"),
                ("great", "素晴らしい"),
            ]),
        );

        dictionaries.insert(
            "zh",
            HashMap::from([
                ("hello", "你好"),
                ("hi", "你好"),
                ("good morning", "早上好"),
                ("good evening", "晚上好"),
                ("thank you", "谢谢"),
                ("thanks", "多谢"),
                ("please", "请"),
                ("yes", "是"),
                ("no", "不"),
                ("welcome", "欢迎"),
                ("today", "今天"),
                ("presentation", "演示"),
                ("meeting", "会议"),
                ("real time", "实时"),
                ("live", "直播"),
                ("translation", "翻译"),
                ("fast", "快速"),
                ("this", "这个"),
                ("is", "是"),
                ("a", "一个"),
                ("test", "测试"),
                ("working", "正在工作"),
            ]),
        );

        dictionaries.insert(
            "ko",
            HashMap::from([
                ("hello", "안녕하세요"),
                ("hi", "안녕"),
                ("good morning", "좋은 아침"),
                ("good evening", "좋은 저녁"),
                ("thank you", "감사합니다"),
                ("thanks", "고마워"),
                ("please", "부탁합니다"),
                ("yes", "네"),
                ("no", "아니요"),
                ("welcome", "환영합니다"),
                ("today", "오늘"),
                ("real time", "실시간"),
                ("live", "라이브"),
                ("translation", "번역"),
            ]),
        );

        dictionaries.insert(
            "it",
            HashMap::from([
                ("hello", "ciao"),
                ("hi", "ciao"),
                ("good morning", "buongiorno"),
                ("good evening", "buonasera"),
                ("thank you", "grazie"),
                ("thanks", "grazie"),
                ("please", "per favore"),
                ("yes", "sì"),
                ("no", "no"),
                ("welcome", "benvenuto"),
                ("today", "oggi"),
                ("real time", "tempo reale"),
                ("live", "dal vivo"),
                ("translation", "traduzione"),
            ]),
        );

        dictionaries.insert(
            "pt",
            HashMap::from([
                ("hello", "olá"),
                ("hi", "oi"),
                ("good morning", "bom dia"),
                ("good evening", "boa noite"),
                ("thank you", "obrigado"),
                ("thanks", "obrigado"),
                ("please", "por favor"),
                ("yes", "sim"),
                ("no", "não"),
                ("welcome", "bem-vindo"),
                ("today", "hoje"),
                ("real time", "tempo real"),
                ("live", "ao vivo"),
                ("translation", "tradução"),
            ]),
        );

        Self { dictionaries }
    }

    fn dictionary_for(&self, locale: &str) -> Option<&HashMap<&'static str, &'static str>> {
        let lower = locale.trim().to_lowercase();
        if let Some(direct) = self.dictionaries.get(lower.as_str()) {
            return Some(direct);
        }
        let base = lower.split('-').next().unwrap_or(&lower);
        self.dictionaries.get(base)
    }

    fn is_punct(c: char) -> bool {
        matches!(
            c,
            '.' | ',' | '!' | '?' | ':' | ';' | '"' | '\'' | '(' | ')' | '[' | ']' | '{' | '}'
        )
    }

    fn split_punctuation(token: &str) -> (&str, &str, &str) {
        let mut start_byte = 0;
        for (idx, ch) in token.char_indices() {
            if Self::is_punct(ch) {
                start_byte = idx + ch.len_utf8();
            } else {
                break;
            }
        }

        let mut end_byte = token.len();
        for (idx, ch) in token[start_byte..].char_indices().rev() {
            if Self::is_punct(ch) {
                end_byte = start_byte + idx;
            } else {
                break;
            }
        }

        (
            &token[..start_byte],
            &token[start_byte..end_byte],
            &token[end_byte..],
        )
    }

    fn match_case(original_core: &str, translated: &str) -> String {
        if original_core
            .chars()
            .next()
            .is_some_and(|c| c.is_uppercase())
        {
            let mut chars = translated.chars();
            if let Some(first) = chars.next() {
                return format!("{}{}", first.to_uppercase(), chars.as_str());
            }
        }
        translated.to_string()
    }

    /// Translates raw stream text into the target locale in sub-millisecond time
    /// while preserving multi-character leading and trailing punctuation.
    pub fn translate_stream(&self, text: &str, target_locale: &str) -> Option<String> {
        let trimmed = text.trim();
        if trimmed.is_empty() {
            return None;
        }

        let dict = self.dictionary_for(target_locale)?;
        let (whole_lead, whole_core, whole_trail) = Self::split_punctuation(trimmed);
        let whole_lower = whole_core.to_lowercase();

        if let Some(&direct) = dict.get(whole_lower.as_str()) {
            let cased = Self::match_case(whole_core, direct);
            return Some(format!("{whole_lead}{cased}{whole_trail}"));
        }

        let words: Vec<&str> = trimmed.split_whitespace().collect();
        if words.is_empty() {
            return None;
        }

        let mut result_words = Vec::with_capacity(words.len());
        for word in words {
            let (lead, core, trail) = Self::split_punctuation(word);
            if core.is_empty() {
                result_words.push(word.to_string());
                continue;
            }
            let lower_core = core.to_lowercase();
            let &translated = dict.get(lower_core.as_str())?;
            let formatted = Self::match_case(core, translated);
            result_words.push(format!("{lead}{formatted}{trail}"));
        }

        Some(result_words.join(" "))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preserves_multi_character_punctuation_and_case() {
        let engine = InstantTranslationEngine::new();
        assert_eq!(
            engine.translate_stream("(\"Hello!!\")", "es-ES"),
            Some("(\"Hola!!\")".to_string())
        );
        assert_eq!(
            engine.translate_stream("[Good morning...]", "fr-FR"),
            Some("[Bonjour...]".to_string())
        );
    }

    #[test]
    fn rejects_partial_unknown_sentences() {
        let engine = InstantTranslationEngine::new();
        assert_eq!(engine.translate_stream("hello unknownword", "es"), None);
        assert_eq!(
            engine.translate_stream("This is a test!", "de"),
            Some("Dies ist ein Test!".to_string())
        );
    }
}

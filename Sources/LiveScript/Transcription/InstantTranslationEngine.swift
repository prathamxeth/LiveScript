import Foundation

/// Ultra-low latency (0-2ms) streaming lexical translation engine.
/// Provides instantaneous sub-millisecond translations for live streaming speech tokens
/// while asynchronous neural/cloud engines (Gemini) deliver full context refinement in parallel.
public final class InstantTranslationEngine: @unchecked Sendable {
    public static let shared = InstantTranslationEngine()

    private let phraseDictionary: [String: [String: String]] = [
        "es": [
            // Spanish
            "hello": "hola", "hi": "hola", "good morning": "buenos días", "good afternoon": "buenas tardes",
            "good evening": "buenas noches", "thank you": "gracias", "thanks": "gracias", "please": "por favor",
            "yes": "sí", "no": "no", "welcome": "bienvenido", "welcome to": "bienvenidos a",
            "today": "hoy", "presentation": "presentación", "meeting": "reunión",
            "how are you": "cómo estás", "what": "qué", "how": "cómo", "why": "por qué", "when": "cuándo",
            "where": "dónde", "who": "quién", "this": "esto", "that": "eso", "we": "nosotros", "you": "tú",
            "i": "yo", "they": "ellos", "are": "están", "is": "es", "am": "soy", "will": "va a",
            "can": "puede", "could": "podría", "should": "debería", "have": "tener", "has": "tiene",
            "see": "ver", "look": "mira", "listen": "escucha", "hear": "oye", "speak": "habla",
            "start": "comenzar", "stop": "detener", "clear": "limpiar", "quit": "salir",
            "ultra": "ultra", "fast": "rápido", "latency": "latencia", "audio": "audio", "system": "sistema",
            "real time": "tiempo real", "live": "en vivo", "translation": "traducción", "screen": "pantalla",
            "microphone": "micrófono", "sound": "sonido", "volume": "volumen", "test": "prueba",
            "working": "funcionando", "works": "funciona", "perfect": "perfecto", "great": "genial",
            "good": "bueno", "awesome": "impresionante", "nice": "agradable", "ok": "bien", "okay": "de acuerdo"
        ],
        "fr": [
            // French
            "hello": "bonjour", "hi": "salut", "good morning": "bonjour", "good afternoon": "bon après-midi",
            "good evening": "bonsoir", "thank you": "merci", "thanks": "merci", "please": "s'il vous plaît",
            "yes": "oui", "no": "non", "welcome": "bienvenue", "welcome to": "bienvenue à",
            "today": "aujourd'hui", "presentation": "présentation", "meeting": "réunion",
            "how are you": "comment allez-vous", "what": "quoi", "how": "comment", "why": "pourquoi",
            "real time": "temps réel", "live": "en direct", "translation": "traduction", "fast": "rapide",
            "this": "ceci", "is": "est", "a": "un", "test": "test", "working": "fonctionne", "great": "super"
        ],
        "de": [
            // German
            "hello": "hallo", "hi": "hallo", "good morning": "guten Morgen", "good evening": "guten Abend",
            "thank you": "danke", "thanks": "danke", "please": "bitte", "yes": "ja", "no": "nein",
            "welcome": "willkommen", "today": "heute", "presentation": "Präsentation", "meeting": "Besprechung",
            "real time": "Echtzeit", "live": "live", "translation": "Übersetzung", "fast": "schnell",
            "this": "dies", "is": "ist", "a": "ein", "test": "Test", "works": "funktioniert", "great": "toll"
        ],
        "hi": [
            // Hindi
            "hello": "नमस्ते", "hi": "नमस्ते", "good morning": "शुभ प्रभात", "good evening": "शुभ संध्या",
            "thank you": "धन्यवाद", "thanks": "धन्यवाद", "please": "कृपया", "yes": "हाँ", "no": "नहीं",
            "welcome": "स्वागत हे", "today": "आज", "presentation": "प्रस्तुति", "meeting": "मीटिंग",
            "how are you": "आप कैसे हैं", "real time": "रीयल-टाइम", "live": "लाइव", "translation": "अनुवाद",
            "this": "यह", "is": "है", "a": "एक", "test": "परीक्षण", "working": "काम कर रहा है"
        ],
        "ja": [
            // Japanese
            "hello": "こんにちは", "hi": "こんにちは", "good morning": "おはようございます", "good evening": "こんばんは",
            "thank you": "ありがとうございます", "thanks": "ありがとう", "please": "お願いします", "yes": "はい", "no": "いいえ",
            "welcome": "ようこそ", "today": "今日", "presentation": "プレゼンテーション", "meeting": "会議",
            "real time": "リアルタイム", "live": "ライブ", "translation": "翻訳", "fast": "高速",
            "this": "これ", "is": "は", "a": "ひとつの", "test": "テスト", "working": "動いています", "great": "素晴らしい"
        ],
        "zh": [
            // Chinese
            "hello": "你好", "hi": "你好", "good morning": "早上好", "good evening": "晚上好",
            "thank you": "谢谢", "thanks": "多谢", "please": "请", "yes": "是", "no": "不",
            "welcome": "欢迎", "today": "今天", "presentation": "演示", "meeting": "会议",
            "real time": "实时", "live": "直播", "translation": "翻译", "fast": "快速",
            "this": "这个", "is": "是", "a": "一个", "test": "测试", "working": "正在工作"
        ],
        "ko": [
            // Korean
            "hello": "안녕하세요", "hi": "안녕", "good morning": "좋은 아침", "good evening": "좋은 저녁",
            "thank you": "감사합니다", "thanks": "고마워", "please": "부탁합니다", "yes": "네", "no": "아니요",
            "welcome": "환영합니다", "today": "오늘", "real time": "실시간", "live": "라이브", "translation": "번역"
        ],
        "it": [
            // Italian
            "hello": "ciao", "hi": "ciao", "good morning": "buongiorno", "good evening": "buonasera",
            "thank you": "grazie", "thanks": "grazie", "please": "per favore", "yes": "sì", "no": "no",
            "welcome": "benvenuto", "today": "oggi", "real time": "tempo reale", "live": "dal vivo", "translation": "traduzione"
        ],
        "pt": [
            // Portuguese
            "hello": "olá", "hi": "oi", "good morning": "bom dia", "good evening": "boa noite",
            "thank you": "obrigado", "thanks": "obrigado", "please": "por favor", "yes": "sim", "no": "não",
            "welcome": "bem-vindo", "today": "hoje", "real time": "tempo real", "live": "ao vivo", "translation": "tradução"
        ]
    ]

    private init() {}

    private func dictionaryFor(locale: String) -> [String: String]? {
        let clean = locale.lowercased()
        if let direct = phraseDictionary[clean] {
            return direct
        }
        let prefix2 = String(clean.prefix(2))
        if let direct2 = phraseDictionary[prefix2] {
            return direct2
        }
        for (key, dict) in phraseDictionary {
            if key == clean || clean.hasPrefix(key) || key.hasPrefix(prefix2) {
                return dict
            }
        }
        return nil
    }

    /// Translates raw stream text into target locale in sub-millisecond time.
    public func translateStream(text: String, targetLocale: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        guard let dict = dictionaryFor(locale: targetLocale) else {
            return ""
        }

        let punct = CharacterSet(charactersIn: ".,!?:;\"'()[]{}")
        let cleanLower = trimmed.lowercased().trimmingCharacters(in: punct)

        // 1. Direct whole-phrase lookup
        if let direct = dict[cleanLower] {
            return matchCase(original: trimmed, translated: direct)
        }

        // 2. Multi-word lookup only if EVERY word is mapped to the target language
        let words = trimmed.components(separatedBy: " ").filter { !$0.isEmpty }
        guard !words.isEmpty else { return "" }

        var resultWords: [String] = []
        for word in words {
            let cleanWord = word.lowercased().trimmingCharacters(in: punct)
            guard let trans = dict[cleanWord] else {
                // If even one word is missing from the dictionary, do NOT return a broken half-English sentence!
                return ""
            }
            let leadingPunct = (word.first != nil && ",.!?:;\"'([]{}".contains(word.first!)) ? String(word.first!) : ""
            let trailingPunct = (word.last != nil && ",.!?:;\"')]{}".contains(word.last!)) ? String(word.last!) : ""
            let formatted = matchCase(original: cleanWord, translated: trans)
            resultWords.append("\(leadingPunct)\(formatted)\(trailingPunct)")
        }

        return resultWords.joined(separator: " ")
    }

    private func matchCase(original: String, translated: String) -> String {
        if original.first?.isUppercase == true {
            return translated.prefix(1).uppercased() + translated.dropFirst()
        }
        return translated
    }
}

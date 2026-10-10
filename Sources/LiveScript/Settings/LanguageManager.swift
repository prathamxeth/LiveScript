import Foundation
import Speech

/// Represents any Apple-supported speech recognition & translation language
public struct SupportedLanguage: Identifiable, Hashable, Sendable {
    public let id: String // e.g. "en-US", "es-ES", "hi-IN"
    public let displayName: String // e.g. "English (United States)"
    public let languageName: String // e.g. "English", "Spanish", "Hindi"
    public let countryName: String // e.g. "United States", "Spain", "India"
    public let nativeName: String // Localized in its own language, e.g. "Español", "हिन्दी"
    public let flag: String // e.g. "🇺🇸", "🇪🇸", "🇮🇳"
    public let localeIdentifier: String

    public init(
        id: String,
        displayName: String,
        languageName: String,
        countryName: String,
        nativeName: String,
        flag: String,
        localeIdentifier: String
    ) {
        self.id = id
        self.displayName = displayName
        self.languageName = languageName
        self.countryName = countryName
        self.nativeName = nativeName
        self.flag = flag
        self.localeIdentifier = localeIdentifier
    }
}

/// Catalog and real-time search engine for all Apple speech recognition languages
public final class LanguageManager: @unchecked Sendable {
    public static let shared = LanguageManager()

    public let allLanguages: [SupportedLanguage]

    // Complete fallback catalog of all 65+ Apple Speech locales in case system returns partial list
    private static let standardLocaleIDs: [String] = [
        "en-US", "en-GB", "en-AU", "en-CA", "en-IN", "en-IE", "en-NZ", "en-ZA", "en-SG", "en-PH",
        "es-ES", "es-MX", "es-US", "es-CL", "es-CO",
        "fr-FR", "fr-CA", "fr-CH", "fr-BE",
        "de-DE", "de-AT", "de-CH",
        "it-IT", "it-CH",
        "ja-JP",
        "zh-CN", "zh-TW", "zh-HK", "yue-CN",
        "hi-IN", "bn-IN", "gu-IN", "kn-IN", "ml-IN", "mr-IN", "pa-IN", "ta-IN", "te-IN", "ur-PK",
        "ko-KR",
        "pt-BR", "pt-PT",
        "ru-RU", "uk-UA",
        "ar-SA", "ar-AE",
        "tr-TR",
        "nl-NL", "nl-BE",
        "sv-SE", "da-DK", "fi-FI", "nb-NO",
        "pl-PL", "cs-CZ", "sk-SK", "hu-HU", "ro-RO", "el-GR", "hr-HR", "ca-ES",
        "th-TH", "vi-VN", "id-ID", "ms-MY", "he-IL"
    ]

    private init() {
        let systemLocales = SFSpeechRecognizer.supportedLocales()
        var uniqueIDs = Set<String>()

        for loc in systemLocales {
            uniqueIDs.insert(loc.identifier)
        }
        for fallbackID in Self.standardLocaleIDs {
            uniqueIDs.insert(fallbackID)
        }

        let englishLocale = Locale(identifier: "en-US")
        var list: [SupportedLanguage] = []

        for id in uniqueIDs {
            let loc = Locale(identifier: id)
            let engDisplayName = englishLocale.localizedString(forIdentifier: id) ?? id
            let langCode = loc.language.languageCode?.identifier ?? (id.split(separator: "-").first.map(String.init) ?? "")
            let regionCode = loc.language.region?.identifier ?? (id.split(separator: "-").dropFirst().first.map(String.init) ?? "")

            let langName = englishLocale.localizedString(forLanguageCode: langCode) ?? langCode
            let countryName = englishLocale.localizedString(forRegionCode: regionCode) ?? regionCode
            let native = loc.localizedString(forIdentifier: id) ?? engDisplayName
            let flag = Self.flagForLocaleIdentifier(id)

            let lang = SupportedLanguage(
                id: id,
                displayName: engDisplayName,
                languageName: langName,
                countryName: countryName,
                nativeName: native,
                flag: flag,
                localeIdentifier: id
            )
            list.append(lang)
        }

        // Priority sort: most popular languages first, then alphabetical by English display name
        let priorityCodes = [
            "en-US", "en-GB", "es-ES", "es-MX", "fr-FR", "de-DE", "ja-JP", "zh-CN", "hi-IN",
            "it-IT", "ko-KR", "pt-BR", "ru-RU", "ar-SA", "tr-TR", "nl-NL", "sv-SE", "vi-VN", "th-TH"
        ]

        self.allLanguages = list.sorted { a, b in
            let aIdx = priorityCodes.firstIndex(of: a.id) ?? 999
            let bIdx = priorityCodes.firstIndex(of: b.id) ?? 999
            if aIdx != bIdx {
                return aIdx < bIdx
            }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    /// Filters all languages by search query across display name, language name, country name, native name, code, or flag
    public func filter(query: String) -> [SupportedLanguage] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return allLanguages }

        return allLanguages.filter { lang in
            lang.displayName.lowercased().contains(trimmed) ||
            lang.languageName.lowercased().contains(trimmed) ||
            lang.countryName.lowercased().contains(trimmed) ||
            lang.nativeName.lowercased().contains(trimmed) ||
            lang.id.lowercased().contains(trimmed) ||
            lang.flag.contains(trimmed)
        }
    }

    /// Converts locale identifier (e.g. "en-US", "es-ES", "ja-JP") into country flag emoji
    private static func flagForLocaleIdentifier(_ identifier: String) -> String {
        let parts = identifier.replacingOccurrences(of: "_", with: "-").split(separator: "-")
        guard parts.count >= 2 else {
            return "🌐"
        }

        let countryCode = String(parts[1]).uppercased()
        guard countryCode.count == 2 else {
            return "🌐"
        }

        let base: UInt32 = 127397
        var flag = ""
        for scalar in countryCode.unicodeScalars {
            if let s = UnicodeScalar(base + scalar.value) {
                flag.append(String(s))
            }
        }
        return flag.isEmpty ? "🌐" : flag
    }
}


export type EngineMode = "localOnDevice" | "geminiLive";

export type AudioInputSource =
  | "microphone"
  | "systemAudio"
  | "combined"
  | "adaptive";

export interface PipelineSnapshot {
  engineMode: EngineMode;
  audioSource: AudioInputSource;
  isPaused: boolean;
  isMutedForPlayback: boolean;
  hasGroqKey: boolean;
  groqKeyMask: string | null;
  googleTranslationEnabled: boolean;
  currentTranscript: string;
  translatedTranscript: string;
  detectedLanguageCode: string | null;
  detectedLanguageName: string | null;
  sourceLanguageCode: string;
  targetLanguageCode: string;
  targetLanguageName: string;
  voiceCommandFeedback: string | null;
}

export interface NotchGeometry {
  hasHardwareNotch: boolean;
  notchWidth: number;
  notchHeight: number;
  screenWidth: number;
  screenHeight: number;
  isWaylandGnomeFallback: boolean;
}

export interface LanguageOption {
  code: string;
  flag: string;
  name: string;
}

export const SPOKEN_LANGUAGES: LanguageOption[] = [
  { code: "auto", flag: "🌐", name: "Auto-Detect" },
  { code: "en-US", flag: "🇺🇸", name: "English" },
  { code: "hi-IN", flag: "🇮🇳", name: "Hindi" },
  { code: "es-ES", flag: "🇪🇸", name: "Spanish" },
  { code: "fr-FR", flag: "🇫🇷", name: "French" },
  { code: "de-DE", flag: "🇩🇪", name: "German" },
  { code: "ja-JP", flag: "🇯🇵", name: "Japanese" },
  { code: "zh-CN", flag: "🇨🇳", name: "Chinese" },
  { code: "it-IT", flag: "🇮🇹", name: "Italian" },
  { code: "ko-KR", flag: "🇰🇷", name: "Korean" },
  { code: "pt-BR", flag: "🇧🇷", name: "Portuguese" },
  { code: "ru-RU", flag: "🇷🇺", name: "Russian" },
  { code: "ar-SA", flag: "🇸🇦", name: "Arabic" },
];

export const TARGET_LANGUAGES: LanguageOption[] = [
  { code: "same", flag: "⚡", name: "Original" },
  { code: "ja", flag: "🇯🇵", name: "Japanese" },
  { code: "en", flag: "🇺🇸", name: "English" },
  { code: "hi", flag: "🇮🇳", name: "Hindi" },
  { code: "es", flag: "🇪🇸", name: "Spanish" },
  { code: "fr", flag: "🇫🇷", name: "French" },
  { code: "de", flag: "🇩🇪", name: "German" },
  { code: "zh", flag: "🇨🇳", name: "Chinese" },
  { code: "ko", flag: "🇰🇷", name: "Korean" },
  { code: "it", flag: "🇮🇹", name: "Italian" },
  { code: "pt", flag: "🇧🇷", name: "Portuguese" },
  { code: "ru", flag: "🇷🇺", name: "Russian" },
  { code: "ar", flag: "🇸🇦", name: "Arabic" },
];

export function normalizeLocaleCode(code: string | null | undefined): string {
  if (!code) return "";
  return code.trim().toLowerCase().split("-")[0] ?? "";
}

export function isSameLanguage(
  inputCode: string | null | undefined,
  targetCode: string
): boolean {
  if (!inputCode || inputCode === "auto" || targetCode === "same") {
    return false;
  }
  return normalizeLocaleCode(inputCode) === normalizeLocaleCode(targetCode);
}

export function localizedListeningLabel(targetCode: string): string {
  const base = normalizeLocaleCode(targetCode);
  switch (base) {
    case "ja":
      return "聞き取り中";
    case "es":
      return "Escuchando";
    case "fr":
      return "Écoute";
    case "de":
      return "Zuhören";
    case "zh":
      return "聆听中";
    case "ko":
      return "청취 중";
    case "hi":
      return "सुन रहे हैं";
    case "it":
      return "In ascolto";
    case "pt":
      return "Ouvindo";
    case "ru":
      return "Прослушивание";
    case "ar":
      return "الاستماع";
    default:
      return "Listening";
  }
}

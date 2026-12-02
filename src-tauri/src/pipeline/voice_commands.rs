#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize)]
#[serde(rename_all = "camelCase")]
pub enum VoiceCommand {
    Quit,
    Clear,
    Resume,
    Pause,
}

impl VoiceCommand {
    pub fn feedback_message(self) -> &'static str {
        match self {
            Self::Quit => "Quitting LiveScript...",
            Self::Clear => "Screen Cleared",
            Self::Resume => "Translation Resumed",
            Self::Pause => "Translation Stopped",
        }
    }
}

const QUIT_COMMANDS: &[&str] = &[
    "quit",
    "exit",
    "quit app",
    "exit app",
    "close app",
    "quit livescript",
    "exit livescript",
];

const CLEAR_COMMANDS: &[&str] = &[
    "clear",
    "clear screen",
    "clear text",
    "reset",
    "reset screen",
    "clean screen",
];

const RESUME_COMMANDS: &[&str] = &[
    "continue",
    "resume",
    "continue translation",
    "resume translation",
    "unpause",
];

const PAUSE_COMMANDS: &[&str] = &["stop", "pause", "stop translation", "pause translation"];

const FILLER_PREFIXES: &[&str] = &["hey livescript", "livescript", "okay", "ok", "please"];

fn strip_outer_punct(s: &str) -> &str {
    s.trim().trim_matches(|c: char| {
        matches!(
            c,
            '.' | ',' | '!' | '?' | ':' | ';' | '"' | '\'' | '“' | '”' | '‘' | '’'
        )
    })
}

fn normalize_command_text(raw: &str) -> String {
    let mut normalized = strip_outer_punct(raw)
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase();

    for prefix in FILLER_PREFIXES {
        if let Some(rest) = normalized.strip_prefix(prefix) {
            if rest.starts_with(|c: char| {
                c.is_whitespace() || matches!(c, ',' | '.' | '!' | '?' | ':')
            }) {
                normalized = strip_outer_punct(rest).trim().to_string();
                break;
            }
        }
    }

    strip_outer_punct(&normalized).trim().to_string()
}

/// Detects explicit exact-match voice commands (after stripping Whisper punctuation
/// and common filler prefixes) without dropping normal sentences containing those words.
pub fn detect_voice_command(raw_text: &str) -> Option<VoiceCommand> {
    let cleaned = normalize_command_text(raw_text);
    if cleaned.is_empty() {
        return None;
    }

    if QUIT_COMMANDS.contains(&cleaned.as_str()) {
        return Some(VoiceCommand::Quit);
    }
    if CLEAR_COMMANDS.contains(&cleaned.as_str()) {
        return Some(VoiceCommand::Clear);
    }
    if RESUME_COMMANDS.contains(&cleaned.as_str()) {
        return Some(VoiceCommand::Resume);
    }
    if PAUSE_COMMANDS.contains(&cleaned.as_str()) {
        return Some(VoiceCommand::Pause);
    }

    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_exact_commands_with_punctuation_and_fillers() {
        assert_eq!(
            detect_voice_command("Continue."),
            Some(VoiceCommand::Resume)
        );
        assert_eq!(detect_voice_command("Quit."), Some(VoiceCommand::Quit));
        assert_eq!(
            detect_voice_command("Clear screen!"),
            Some(VoiceCommand::Clear)
        );
        assert_eq!(detect_voice_command("Pause"), Some(VoiceCommand::Pause));
        assert_eq!(
            detect_voice_command("Okay, clear screen."),
            Some(VoiceCommand::Clear)
        );
        assert_eq!(
            detect_voice_command("Please resume translation!"),
            Some(VoiceCommand::Resume)
        );
        assert_eq!(
            detect_voice_command("Hey LiveScript, close app."),
            Some(VoiceCommand::Quit)
        );
    }

    #[test]
    fn does_not_drop_normal_sentences_containing_command_words() {
        assert_eq!(detect_voice_command("The audio is very clear today"), None);
        assert_eq!(detect_voice_command("Let's continue the meeting"), None);
        assert_eq!(detect_voice_command("Please send me your resume"), None);
        assert_eq!(detect_voice_command("Stop by the store later"), None);
        assert_eq!(detect_voice_command("Start the presentation now"), None);
    }
}

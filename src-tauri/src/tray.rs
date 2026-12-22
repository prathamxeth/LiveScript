use std::sync::Arc;

use tauri::menu::{CheckMenuItemBuilder, MenuBuilder, MenuItemBuilder, SubmenuBuilder};
use tauri::tray::TrayIconBuilder;
use tauri::{AppHandle, Emitter, Manager};

use crate::audio::AudioCaptureManager;
use crate::pipeline::{AudioInputSource, EngineMode, PipelineManager};

const POPULAR_SPOKEN: &[(&str, &str)] = &[
    ("auto", "🌐 Auto-Detect"),
    ("en-US", "🇺🇸 English (US)"),
    ("hi-IN", "🇮🇳 Hindi"),
    ("es-ES", "🇪🇸 Spanish"),
    ("fr-FR", "🇫🇷 French"),
    ("de-DE", "🇩🇪 German"),
    ("ja-JP", "🇯🇵 Japanese"),
    ("zh-CN", "🇨🇳 Chinese"),
    ("ko-KR", "🇰🇷 Korean"),
    ("it-IT", "🇮🇹 Italian"),
    ("pt-BR", "🇧🇷 Portuguese"),
    ("ru-RU", "🇷🇺 Russian"),
    ("ar-SA", "🇸🇦 Arabic"),
];

const POPULAR_TARGETS: &[(&str, &str, &str)] = &[
    ("same", "Original (No Translation)", "Original"),
    ("ja", "🇯🇵 Japanese", "Japanese"),
    ("en", "🇺🇸 English", "English"),
    ("hi", "🇮🇳 Hindi", "Hindi"),
    ("es", "🇪🇸 Spanish", "Spanish"),
    ("fr", "🇫🇷 French", "French"),
    ("de", "🇩🇪 German", "German"),
    ("zh", "🇨🇳 Chinese", "Chinese"),
    ("ko", "🇰🇷 Korean", "Korean"),
    ("it", "🇮🇹 Italian", "Italian"),
    ("pt", "🇧🇷 Portuguese", "Portuguese"),
    ("ru", "🇷🇺 Russian", "Russian"),
    ("ar", "🇸🇦 Arabic", "Arabic"),
];

pub fn build_tray_menu(
    app: &AppHandle,
    pipeline: &PipelineManager,
) -> tauri::Result<tauri::menu::Menu<tauri::Wry>> {
    let snap = pipeline.snapshot();
    let is_visible = app
        .get_webview_window("main")
        .and_then(|w| w.is_visible().ok())
        .unwrap_or(true);

    let toggle_hud = MenuItemBuilder::with_id(
        "toggle_hud",
        if is_visible {
            "Hide Dynamic Island HUD"
        } else {
            "Show Dynamic Island HUD"
        },
    )
    .build(app)?;

    let toggle_pause = MenuItemBuilder::with_id(
        "toggle_pause",
        if snap.is_paused {
            "Resume Transcription"
        } else {
            "Pause Transcription"
        },
    )
    .build(app)?;

    // Input Source Submenu
    let src_mic = CheckMenuItemBuilder::with_id("src_mic", "Microphone (Your Voice)")
        .checked(snap.audio_source == AudioInputSource::Microphone)
        .build(app)?;
    let src_sys = CheckMenuItemBuilder::with_id("src_sys", "System Audio (Meetings / Apps)")
        .checked(snap.audio_source == AudioInputSource::SystemAudio)
        .build(app)?;
    let src_both = CheckMenuItemBuilder::with_id("src_both", "Both (Mic + System Audio)")
        .checked(snap.audio_source == AudioInputSource::Combined)
        .build(app)?;
    let src_adaptive = CheckMenuItemBuilder::with_id("src_adaptive", "Adaptive (Auto-Detect)")
        .checked(snap.audio_source == AudioInputSource::Adaptive)
        .build(app)?;

    let source_menu = SubmenuBuilder::new(app, "Audio Input Source")
        .item(&src_mic)
        .item(&src_sys)
        .item(&src_both)
        .item(&src_adaptive)
        .build()?;

    // Engine Submenu
    let eng_local =
        CheckMenuItemBuilder::with_id("eng_local", "Local / On-Device (Whisper · Zero Network)")
            .checked(snap.engine_mode == EngineMode::LocalOnDevice)
            .build(app)?;
    let eng_gemini = CheckMenuItemBuilder::with_id("eng_gemini", "External API Key (Cloud)")
        .checked(snap.engine_mode == EngineMode::GeminiLive)
        .build(app)?;

    let engine_menu = SubmenuBuilder::new(app, "AI Transcription Engine")
        .item(&eng_local)
        .item(&eng_gemini)
        .build()?;

    // Spoken Language Submenu
    let mut spoken_builder = SubmenuBuilder::new(app, "Spoken Input Language");
    for (code, label) in POPULAR_SPOKEN {
        let item = CheckMenuItemBuilder::with_id(format!("spoken_{code}"), *label)
            .checked(snap.source_language_code.eq_ignore_ascii_case(code))
            .build(app)?;
        spoken_builder = spoken_builder.item(&item);
    }
    let spoken_menu = spoken_builder.build()?;

    // Target Language Submenu
    let target_base = snap
        .target_language_code
        .split('-')
        .next()
        .unwrap_or(&snap.target_language_code)
        .to_lowercase();
    let mut target_builder = SubmenuBuilder::new(app, "Convert Audio To");
    for (code, label, _) in POPULAR_TARGETS {
        let item = CheckMenuItemBuilder::with_id(format!("target_{code}"), *label)
            .checked(target_base == *code)
            .build(app)?;
        target_builder = target_builder.item(&item);
    }
    let target_menu = target_builder.build()?;

    let api_key_item =
        MenuItemBuilder::with_id("open_api_key", "Configure External API Key...").build(app)?;
    let clear_item = MenuItemBuilder::with_id("clear_screen", "Clear Screen").build(app)?;
    let quit_item = MenuItemBuilder::with_id("quit", "Quit LiveScript").build(app)?;

    MenuBuilder::new(app)
        .item(&toggle_hud)
        .item(&toggle_pause)
        .separator()
        .item(&source_menu)
        .item(&engine_menu)
        .separator()
        .item(&spoken_menu)
        .item(&target_menu)
        .separator()
        .item(&api_key_item)
        .item(&clear_item)
        .separator()
        .item(&quit_item)
        .build()
}

pub fn setup_tray(app: &AppHandle, pipeline: Arc<PipelineManager>) -> tauri::Result<()> {
    let menu = build_tray_menu(app, &pipeline)?;
    let mut builder = TrayIconBuilder::with_id("livescript-tray")
        .menu(&menu)
        .tooltip("LiveScript — Dynamic Island Live Translation")
        .icon(tauri::include_image!("icons/tray-icon.png"));

    #[cfg(target_os = "macos")]
    {
        builder = builder.icon_as_template(true);
    }

    let pipeline_for_events = Arc::clone(&pipeline);
    builder
        .on_menu_event(move |app, event| {
            let id = event.id().as_ref();
            match id {
                "toggle_hud" => {
                    if let Some(win) = app.get_webview_window("main") {
                        let visible = win.is_visible().unwrap_or(true);
                        if visible {
                            let _ = win.hide();
                        } else {
                            let _ = win.show();
                        }
                    }
                }
                "toggle_pause" => {
                    let snap = pipeline_for_events.snapshot();
                    if snap.is_paused {
                        pipeline_for_events.resume();
                    } else {
                        pipeline_for_events.pause();
                    }
                }
                "src_mic" => {
                    pipeline_for_events.set_audio_source(AudioInputSource::Microphone);
                    if let Some(audio) = app.try_state::<Arc<AudioCaptureManager>>() {
                        audio.set_source(AudioInputSource::Microphone);
                    }
                }
                "src_sys" => {
                    pipeline_for_events.set_audio_source(AudioInputSource::SystemAudio);
                    if let Some(audio) = app.try_state::<Arc<AudioCaptureManager>>() {
                        audio.set_source(AudioInputSource::SystemAudio);
                    }
                }
                "src_both" => {
                    pipeline_for_events.set_audio_source(AudioInputSource::Combined);
                    if let Some(audio) = app.try_state::<Arc<AudioCaptureManager>>() {
                        audio.set_source(AudioInputSource::Combined);
                    }
                }
                "src_adaptive" => {
                    pipeline_for_events.set_audio_source(AudioInputSource::Adaptive);
                    if let Some(audio) = app.try_state::<Arc<AudioCaptureManager>>() {
                        audio.set_source(AudioInputSource::Adaptive);
                    }
                }
                "eng_local" => {
                    pipeline_for_events.set_engine_mode(EngineMode::LocalOnDevice);
                    pipeline_for_events.ensure_default_local_model_async();
                }
                "eng_gemini" => pipeline_for_events.set_engine_mode(EngineMode::GeminiLive),
                "open_api_key" => {
                    if let Some(win) = app.get_webview_window("main") {
                        let _ = win.show();
                    }
                    let _ = app.emit("open-api-key-modal", ());
                }
                "clear_screen" => pipeline_for_events.clear(),
                "quit" => app.exit(0),
                other if other.starts_with("spoken_") => {
                    let code = other.trim_start_matches("spoken_").to_string();
                    let snap = pipeline_for_events.snapshot();
                    pipeline_for_events.set_languages(
                        code,
                        snap.target_language_code,
                        snap.target_language_name,
                    );
                }
                other if other.starts_with("target_") => {
                    let code = other.trim_start_matches("target_");
                    let name = POPULAR_TARGETS
                        .iter()
                        .find(|(c, _, _)| *c == code)
                        .map(|(_, _, n)| *n)
                        .unwrap_or("English");
                    let snap = pipeline_for_events.snapshot();
                    pipeline_for_events.set_languages(
                        snap.source_language_code,
                        code.to_string(),
                        name.to_string(),
                    );
                }
                _ => {}
            }

            let snap = pipeline_for_events.snapshot();
            let _ = app.emit("pipeline-state-changed", &snap);
            if let Some(tray) = app.tray_by_id("livescript-tray") {
                if let Ok(new_menu) = build_tray_menu(app, &pipeline_for_events) {
                    let _ = tray.set_menu(Some(new_menu));
                }
            }
        })
        .build(app)?;

    Ok(())
}

pub mod audio;
pub mod pipeline;
pub mod tray;
pub mod window;

use std::sync::{Arc, Mutex};

use tauri::{AppHandle, Emitter, Manager, RunEvent, State};

use self::audio::AudioCaptureManager;
use self::pipeline::{AudioInputSource, EngineMode, PipelineManager, PipelineSnapshot};
use self::window::{ClickThroughController, NotchGeometry, PillBounds};

const MAX_API_KEY_LEN: usize = 256;
const MAX_LOCALE_LEN: usize = 32;
const MAX_LANG_NAME_LEN: usize = 64;
const MAX_TEXT_LEN: usize = 4096;

pub fn validate_api_key(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.len() > MAX_API_KEY_LEN {
        return Err("API key exceeds maximum length".to_string());
    }
    if trimmed.chars().any(|c| c.is_control()) {
        return Err("API key contains invalid control characters".to_string());
    }
    Ok(trimmed.to_string())
}

pub fn validate_locale_code(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.len() > MAX_LOCALE_LEN {
        return Err("invalid locale code length".to_string());
    }
    if !trimmed
        .chars()
        .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err("locale code contains invalid characters".to_string());
    }
    Ok(trimmed.to_string())
}

pub fn validate_language_name(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.len() > MAX_LANG_NAME_LEN {
        return Err("invalid language name length".to_string());
    }
    if trimmed.chars().any(|c| c.is_control()) {
        return Err("language name contains invalid control characters".to_string());
    }
    Ok(trimmed.to_string())
}

pub fn validate_transcript_text(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.len() > MAX_TEXT_LEN {
        return Err("text exceeds maximum allowed length".to_string());
    }
    if trimmed
        .chars()
        .any(|c| c.is_control() && c != '\n' && c != '\t')
    {
        return Err("text contains invalid control characters".to_string());
    }
    Ok(trimmed.to_string())
}

pub fn validate_model_name(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty()
        || trimmed.len() > 128
        || trimmed.contains('/')
        || trimmed.contains('\\')
        || trimmed.contains("..")
        || !trimmed
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'))
    {
        return Err("invalid model name".to_string());
    }
    Ok(trimmed.to_string())
}

pub fn clamp_pill_bounds(bounds: PillBounds) -> PillBounds {
    let clamp_finite = |v: f64, min: f64, max: f64, fallback: f64| {
        if v.is_finite() {
            v.clamp(min, max)
        } else {
            fallback
        }
    };
    PillBounds {
        x: clamp_finite(bounds.x, 0.0, 4096.0, 0.0),
        y: clamp_finite(bounds.y, 0.0, 2160.0, 0.0),
        width: clamp_finite(bounds.width, 0.0, 1280.0, 440.0),
        height: clamp_finite(bounds.height, 0.0, 720.0, 44.0),
    }
}

fn sync_tray(app: &AppHandle, pipeline: &Arc<PipelineManager>) {
    let snap = pipeline.snapshot();
    let _ = app.emit("pipeline-state-changed", &snap);

    let app_handle = app.clone();
    let pipeline_clone = Arc::clone(pipeline);
    let _ = app.run_on_main_thread(move || {
        if let Some(tray) = app_handle.tray_by_id("livescript-tray") {
            if let Ok(menu) = tray::build_tray_menu(&app_handle, &pipeline_clone) {
                let _ = tray.set_menu(Some(menu));
            }
        }
    });
}

#[tauri::command]
fn get_notch_geometry(geometry: State<'_, Mutex<NotchGeometry>>) -> NotchGeometry {
    geometry.lock().map(|g| g.clone()).unwrap_or(NotchGeometry {
        has_hardware_notch: false,
        notch_width: 210.0,
        notch_height: 32.0,
        screen_width: 1440.0,
        screen_height: 900.0,
        is_wayland_gnome_fallback: false,
    })
}

#[tauri::command]
fn update_pill_bounds(bounds: PillBounds, controller: State<'_, Arc<ClickThroughController>>) {
    controller.update_bounds(clamp_pill_bounds(bounds));
}

#[tauri::command]
fn get_pipeline_state(pipeline: State<'_, Arc<PipelineManager>>) -> PipelineSnapshot {
    pipeline.snapshot()
}

#[tauri::command]
fn set_audio_source(
    source: AudioInputSource,
    app: AppHandle,
    pipeline: State<'_, Arc<PipelineManager>>,
    audio: State<'_, Arc<AudioCaptureManager>>,
) -> PipelineSnapshot {
    pipeline.set_audio_source(source);
    audio.set_source(source);
    sync_tray(&app, &pipeline);
    pipeline.snapshot()
}

#[tauri::command]
fn set_engine_mode(
    mode: EngineMode,
    app: AppHandle,
    pipeline: State<'_, Arc<PipelineManager>>,
) -> PipelineSnapshot {
    pipeline.set_engine_mode(mode);
    if mode == EngineMode::LocalOnDevice {
        pipeline.inner().ensure_default_local_model_async();
    }
    sync_tray(&app, &pipeline);
    pipeline.snapshot()
}

#[tauri::command]
fn set_groq_api_key(
    api_key: String,
    app: AppHandle,
    pipeline: State<'_, Arc<PipelineManager>>,
) -> Result<PipelineSnapshot, String> {
    let validated = validate_api_key(&api_key)?;
    let is_clearing = validated.is_empty();
    pipeline.set_groq_api_key(validated)?;
    if is_clearing {
        pipeline.inner().ensure_default_local_model_async();
    }
    sync_tray(&app, &pipeline);
    Ok(pipeline.snapshot())
}

#[tauri::command]
fn set_google_translation_enabled(
    enabled: bool,
    app: AppHandle,
    pipeline: State<'_, Arc<PipelineManager>>,
) -> PipelineSnapshot {
    pipeline.set_google_translation_enabled(enabled);
    sync_tray(&app, &pipeline);
    pipeline.snapshot()
}

#[tauri::command]
fn set_languages(
    source_code: String,
    target_code: String,
    target_name: String,
    app: AppHandle,
    pipeline: State<'_, Arc<PipelineManager>>,
) -> Result<PipelineSnapshot, String> {
    let src = validate_locale_code(&source_code)?;
    let tgt = validate_locale_code(&target_code)?;
    let name = validate_language_name(&target_name)?;
    pipeline.set_languages(src, tgt, name);
    sync_tray(&app, &pipeline);
    Ok(pipeline.snapshot())
}

#[tauri::command]
fn speak_text(
    text: String,
    language_code: Option<String>,
    pipeline: State<'_, Arc<PipelineManager>>,
) -> Result<(), String> {
    let validated_text = validate_transcript_text(&text)?;
    let validated_lang = match language_code {
        Some(code) => Some(validate_locale_code(&code)?),
        None => None,
    };
    pipeline.speak(&validated_text, validated_lang.as_deref())
}

#[tauri::command]
fn stop_speaking(pipeline: State<'_, Arc<PipelineManager>>) {
    pipeline.stop_speaking();
}

#[tauri::command]
fn pause_pipeline(app: AppHandle, pipeline: State<'_, Arc<PipelineManager>>) -> PipelineSnapshot {
    pipeline.pause();
    sync_tray(&app, &pipeline);
    pipeline.snapshot()
}

#[tauri::command]
fn resume_pipeline(app: AppHandle, pipeline: State<'_, Arc<PipelineManager>>) -> PipelineSnapshot {
    pipeline.resume();
    sync_tray(&app, &pipeline);
    pipeline.snapshot()
}

#[tauri::command]
fn clear_transcript(pipeline: State<'_, Arc<PipelineManager>>) -> PipelineSnapshot {
    pipeline.clear();
    pipeline.snapshot()
}

#[tauri::command]
async fn list_ollama_models() -> Result<Vec<String>, String> {
    let client = reqwest::Client::builder()
        .connect_timeout(std::time::Duration::from_secs(2))
        .timeout(std::time::Duration::from_secs(4))
        .build()
        .map_err(|e| format!("Failed to create HTTP client: {e}"))?;

    let resp = client
        .get("http://127.0.0.1:11434/api/tags")
        .send()
        .await
        .map_err(|_| "Ollama is not running at http://127.0.0.1:11434. Start it with 'ollama serve'.".to_string())?;

    if !resp.status().is_success() {
        return Err(format!("Ollama returned HTTP {}", resp.status()));
    }

    let json: serde_json::Value = resp
        .json()
        .await
        .map_err(|e| format!("Invalid Ollama response: {e}"))?;

    let models: Vec<String> = json
        .get("models")
        .and_then(|m| m.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|item| item.get("name").and_then(|n| n.as_str()).map(|s| s.to_string()))
                .collect()
        })
        .unwrap_or_default();

    if models.is_empty() {
        return Err("Ollama is running, but no models are installed. Run e.g. 'ollama pull llama3.2'.".to_string());
    }

    Ok(models)
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    let pipeline = PipelineManager::new_arc();
    let click_through = Arc::new(ClickThroughController::new());
    let geometry_state = Mutex::new(NotchGeometry {
        has_hardware_notch: false,
        notch_width: 210.0,
        notch_height: 32.0,
        screen_width: 1440.0,
        screen_height: 900.0,
        is_wayland_gnome_fallback: false,
    });

    let pipeline_setup = Arc::clone(&pipeline);
    let click_setup = Arc::clone(&click_through);

    let app = tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| {
            if let Some(win) = app.get_webview_window("main") {
                let _ = win.show();
                let _ = win.set_focus();
            }
        }))
        .manage(pipeline)
        .manage(click_through)
        .manage(geometry_state)
        .setup(move |app| {
            #[cfg(target_os = "macos")]
            app.set_activation_policy(tauri::ActivationPolicy::Accessory);

            pipeline_setup.attach_app_handle(app.handle().clone());
            pipeline_setup.ensure_default_local_model_async();

            if let Some(main_window) = app.get_webview_window("main") {
                let geom = window::configure_overlay_window(&main_window);
                if let Some(state) = app.try_state::<Mutex<NotchGeometry>>() {
                    if let Ok(mut guard) = state.lock() {
                        *guard = geom;
                    }
                }
                let _ = main_window.show();
                click_setup.start_cursor_watcher(main_window);
            }

            let initial_source = pipeline_setup.snapshot().audio_source;
            let audio_manager = Arc::new(AudioCaptureManager::start(
                app.handle().clone(),
                Arc::clone(&pipeline_setup),
                initial_source,
            ));
            app.manage(audio_manager);

            tray::setup_tray(app.handle(), pipeline_setup)?;
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            get_notch_geometry,
            update_pill_bounds,
            get_pipeline_state,
            set_audio_source,
            set_engine_mode,
            set_groq_api_key,
            set_google_translation_enabled,
            set_languages,
            speak_text,
            stop_speaking,
            pause_pipeline,
            resume_pipeline,
            clear_transcript,
            list_ollama_models
        ])
        .build(tauri::generate_context!())
        .expect("error while building LiveScript Tauri application");

    app.run(|_app_handle, event| {
        if let RunEvent::ExitRequested { api, code, .. } = event {
            if code.is_none() {
                api.prevent_exit();
            }
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_ipc_inputs_and_clamps_bounds() {
        assert!(validate_api_key("AIzaSyValidKey_123").is_ok());
        assert!(validate_api_key(&"a".repeat(300)).is_err());
        assert!(validate_api_key("bad\nkey").is_err());

        assert_eq!(validate_locale_code("en-US").as_deref(), Ok("en-US"));
        assert!(validate_locale_code("../etc/passwd").is_err());

        assert!(validate_model_name("ggml-base.bin").is_ok());
        assert!(validate_model_name("../evil.bin").is_err());

        assert!(validate_transcript_text(&"x".repeat(5000)).is_err());
        assert!(validate_transcript_text("hello\x00world").is_err());

        let clamped = clamp_pill_bounds(PillBounds {
            x: -50.0,
            y: f64::NAN,
            width: 9999.0,
            height: 1200.0,
        });
        assert_eq!(clamped.x, 0.0);
        assert_eq!(clamped.y, 0.0);
        assert_eq!(clamped.width, 1280.0);
        assert_eq!(clamped.height, 720.0);
    }
}

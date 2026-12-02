const ALLOWED_COMMANDS = new Set([
  "plugin:event|listen",
  "plugin:event|unlisten",
  "plugin:window|start_dragging",
  "get_notch_geometry",
  "update_pill_bounds",
  "get_pipeline_state",
  "set_audio_source",
  "set_engine_mode",
  "set_groq_api_key",
  "set_google_translation_enabled",
  "set_languages",
  "speak_text",
  "stop_speaking",
  "pause_pipeline",
  "resume_pipeline",
  "clear_transcript",
]);

window.__TAURI_ISOLATION_HOOK__ = (payload) => {
  if (!payload || typeof payload !== "object" || typeof payload.cmd !== "string") {
    throw new Error("Blocked malformed Tauri IPC payload");
  }
  if (!ALLOWED_COMMANDS.has(payload.cmd)) {
    throw new Error(`Blocked unauthorized Tauri IPC command: ${payload.cmd}`);
  }
  return payload;
};

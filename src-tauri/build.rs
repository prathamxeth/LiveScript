fn main() {
    #[cfg(target_os = "macos")]
    {
        println!("cargo:rerun-if-changed=src/window/macos_notch.m");
        println!("cargo:rerun-if-changed=src/audio/macos_sck.m");
        println!("cargo:rerun-if-changed=Info.plist");

        cc::Build::new()
            .file("src/window/macos_notch.m")
            .file("src/audio/macos_sck.m")
            .flag("-fobjc-arc")
            .compile("macos_native");

        println!("cargo:rustc-link-lib=framework=AppKit");
        println!("cargo:rustc-link-lib=framework=Foundation");
        println!("cargo:rustc-link-lib=framework=AVFoundation");
        println!("cargo:rustc-link-lib=framework=ScreenCaptureKit");
        println!("cargo:rustc-link-lib=framework=CoreMedia");
        println!("cargo:rustc-link-lib=framework=CoreGraphics");

        if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
            println!(
                "cargo:rustc-link-arg-bin=livescript=-Wl,-sectcreate,__TEXT,__info_plist,{manifest_dir}/Info.plist"
            );
        }
    }

    tauri_build::try_build(tauri_build::Attributes::new().app_manifest(
        tauri_build::AppManifest::new().commands(&[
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
            "list_ollama_models",
        ]),
    ))
    .expect("failed to run tauri-build");
}

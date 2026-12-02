#[cfg(target_os = "macos")]
mod macos_sck;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, SyncSender};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{Device, SampleFormat, Stream, StreamConfig};
use ringbuf::traits::{Consumer, Producer, Split};
use ringbuf::HeapRb;
use tauri::{AppHandle, Emitter};
use zeroize::Zeroize;

use crate::pipeline::{AudioInputSource, PipelineManager};

const TARGET_SAMPLE_RATE: u32 = 16_000;
const FRAME_100MS_SAMPLES: usize = 1_600; // 100ms at 16kHz mono
const RING_CAPACITY: usize = 32_000; // 2s buffer at 16kHz

enum AudioControl {
    Start(AudioInputSource),
    Stop,
    Shutdown,
}

/// Cross-platform live audio capture engine using `cpal` and lock-free `ringbuf` SPSC queues.
/// Captures microphone and system loopback audio, resamples to 16 kHz mono `f32`,
/// emits ~60fps `audio-level` events, and feeds 100ms PCM frames into `PipelineManager`.
pub struct AudioCaptureManager {
    tx: SyncSender<AudioControl>,
    active_source: Arc<Mutex<AudioInputSource>>,
    is_capturing: Arc<AtomicBool>,
}

impl AudioCaptureManager {
    pub fn start(
        app: AppHandle,
        pipeline: Arc<PipelineManager>,
        initial_source: AudioInputSource,
    ) -> Self {
        #[cfg(target_os = "macos")]
        macos_sck::request_microphone_permission();

        let (tx, rx) = mpsc::sync_channel::<AudioControl>(16);
        let active_source = Arc::new(Mutex::new(initial_source));
        let is_capturing = Arc::new(AtomicBool::new(true));

        let mic_rb = HeapRb::<f32>::new(RING_CAPACITY);
        let (mic_prod, mut mic_cons) = mic_rb.split();
        let sys_rb = HeapRb::<f32>::new(RING_CAPACITY);
        let (sys_prod, mut sys_cons) = sys_rb.split();

        let mic_prod = Arc::new(Mutex::new(mic_prod));
        let sys_prod = Arc::new(Mutex::new(sys_prod));

        // Control thread owning non-Send `cpal::Stream` handles safely.
        let mic_prod_ctl = Arc::clone(&mic_prod);
        let sys_prod_ctl = Arc::clone(&sys_prod);
        let source_ctl = Arc::clone(&active_source);
        let capturing_ctl = Arc::clone(&is_capturing);

        let _ = std::thread::Builder::new()
            .name("livescript-audio-ctl".to_string())
            .spawn(move || {
                let mut mic_stream: Option<Stream> = None;
                let mut sys_stream: Option<Stream> = None;
                #[cfg(target_os = "macos")]
                let mut sck_stream: Option<macos_sck::MacOSSckStream> = None;

                apply_audio_source(
                    initial_source,
                    &mut mic_stream,
                    &mut sys_stream,
                    #[cfg(target_os = "macos")]
                    &mut sck_stream,
                    &mic_prod_ctl,
                    &sys_prod_ctl,
                    &source_ctl,
                    &capturing_ctl,
                );

                while let Ok(cmd) = rx.recv() {
                    match cmd {
                        AudioControl::Start(src) => apply_audio_source(
                            src,
                            &mut mic_stream,
                            &mut sys_stream,
                            #[cfg(target_os = "macos")]
                            &mut sck_stream,
                            &mic_prod_ctl,
                            &sys_prod_ctl,
                            &source_ctl,
                            &capturing_ctl,
                        ),
                        AudioControl::Stop => {
                            drop(mic_stream.take());
                            drop(sys_stream.take());
                            #[cfg(target_os = "macos")]
                            drop(sck_stream.take());
                            capturing_ctl.store(false, Ordering::Release);
                        }
                        AudioControl::Shutdown => {
                            drop(mic_stream.take());
                            drop(sys_stream.take());
                            #[cfg(target_os = "macos")]
                            drop(sck_stream.take());
                            capturing_ctl.store(false, Ordering::Release);
                            break;
                        }
                    }
                }
            });

        // 60fps consumer thread draining lock-free ring buffers -> `audio-level` + 100ms PCM frames.
        let source_cons = Arc::clone(&active_source);
        let capturing_cons = Arc::clone(&is_capturing);

        let _ = std::thread::Builder::new()
            .name("livescript-audio-mixer".to_string())
            .spawn(move || {
                let mut pcm_100ms = Vec::with_capacity(FRAME_100MS_SAMPLES);
                let mut mic_scratch = Vec::with_capacity(1024);
                let mut sys_scratch = Vec::with_capacity(1024);
                let mut last_level_emit = Instant::now();
                let mut last_telemetry = Instant::now();

                loop {
                    std::thread::sleep(Duration::from_millis(16));
                    if !capturing_cons.load(Ordering::Acquire) {
                        continue;
                    }

                    mic_scratch.clear();
                    sys_scratch.clear();

                    while let Some(s) = mic_cons.try_pop() {
                        mic_scratch.push(s);
                        if mic_scratch.len() >= 2048 {
                            break;
                        }
                    }
                    while let Some(s) = sys_cons.try_pop() {
                        sys_scratch.push(s);
                        if sys_scratch.len() >= 2048 {
                            break;
                        }
                    }

                    let src = source_cons
                        .lock()
                        .map(|g| *g)
                        .unwrap_or(AudioInputSource::Combined);

                    let mut mixed = mix_frames(src, &mic_scratch, &sys_scratch);
                    high_pass_80hz(&mut mixed);
                    let rms = compute_rms(&mixed);
                    let normalized = (rms * 25.0).clamp(0.0, 1.0);

                    if last_telemetry.elapsed() >= Duration::from_secs(2) {
                        last_telemetry = Instant::now();
                        let mic_peak = mic_scratch
                            .iter()
                            .fold(0.0f32, |acc, &s| acc.max(s.abs()));
                        eprintln!(
                            "[LiveScript Audio] mic_peak={mic_peak:.6} (rms={rms:.6}, mic_frames={}, sys_frames={})",
                            mic_scratch.len(),
                            sys_scratch.len()
                        );
                    }

                    if last_level_emit.elapsed() >= Duration::from_millis(16) {
                        last_level_emit = Instant::now();
                        let _ = app.emit("audio-level", normalized);
                    }

                    if !mixed.is_empty() {
                        pcm_100ms.extend_from_slice(&mixed);
                        mixed.zeroize();
                        while pcm_100ms.len() >= FRAME_100MS_SAMPLES {
                            let mut chunk: Vec<f32> = pcm_100ms.drain(..FRAME_100MS_SAMPLES).collect();
                            if let Some((wav, key, target_lang, seq)) =
                                pipeline.ingest_pcm_16khz(&chunk)
                            {
                                let p = Arc::clone(&pipeline);
                                let app_handle = app.clone();
                                tauri::async_runtime::spawn(async move {
                                    p.process_gemini_chunk(wav, key, target_lang, seq).await;
                                    let snap = p.snapshot();
                                    let _ = app_handle.emit("pipeline-state-changed", &snap);
                                });
                            }
                            chunk.zeroize();
                        }
                    }
                    mic_scratch.zeroize();
                    sys_scratch.zeroize();
                }
            });

        Self {
            tx,
            active_source,
            is_capturing,
        }
    }

    pub fn set_source(&self, source: AudioInputSource) {
        if let Ok(mut g) = self.active_source.lock() {
            *g = source;
        }
        let _ = self.tx.send(AudioControl::Start(source));
    }

    pub fn stop(&self) {
        let _ = self.tx.send(AudioControl::Stop);
    }

    pub fn is_capturing(&self) -> bool {
        self.is_capturing.load(Ordering::Acquire)
    }
}

impl Drop for AudioCaptureManager {
    fn drop(&mut self) {
        let _ = self.tx.send(AudioControl::Shutdown);
    }
}

#[allow(clippy::too_many_arguments)]
fn apply_audio_source(
    src: AudioInputSource,
    mic_stream: &mut Option<Stream>,
    sys_stream: &mut Option<Stream>,
    #[cfg(target_os = "macos")] sck_stream: &mut Option<macos_sck::MacOSSckStream>,
    mic_prod: &Arc<Mutex<ringbuf::HeapProd<f32>>>,
    sys_prod: &Arc<Mutex<ringbuf::HeapProd<f32>>>,
    source_ctl: &Arc<Mutex<AudioInputSource>>,
    capturing_ctl: &Arc<AtomicBool>,
) {
    drop(mic_stream.take());
    drop(sys_stream.take());
    #[cfg(target_os = "macos")]
    drop(sck_stream.take());

    if let Ok(mut g) = source_ctl.lock() {
        *g = src;
    }
    let want_mic = matches!(
        src,
        AudioInputSource::Microphone | AudioInputSource::Combined | AudioInputSource::Adaptive
    );
    let want_sys = matches!(
        src,
        AudioInputSource::SystemAudio | AudioInputSource::Combined | AudioInputSource::Adaptive
    );

    if want_mic {
        *mic_stream = build_mic_stream(Arc::clone(mic_prod));
    }
    if want_sys {
        #[cfg(target_os = "macos")]
        {
            *sck_stream = macos_sck::MacOSSckStream::start(Arc::clone(sys_prod));
            if sck_stream.is_none() {
                *sys_stream = build_loopback_stream(Arc::clone(sys_prod));
            }
        }
        #[cfg(not(target_os = "macos"))]
        {
            *sys_stream = build_loopback_stream(Arc::clone(sys_prod));
        }
    }
    capturing_ctl.store(true, Ordering::Release);
}

fn build_mic_stream(prod: Arc<Mutex<ringbuf::HeapProd<f32>>>) -> Option<Stream> {
    let host = cpal::default_host();
    let Some(device) = host.default_input_device() else {
        eprintln!("[LiveScript Audio] No default microphone input device found");
        return None;
    };
    build_input_stream_for_device(&device, prod)
}

fn build_loopback_stream(prod: Arc<Mutex<ringbuf::HeapProd<f32>>>) -> Option<Stream> {
    let host = cpal::default_host();

    // Windows WASAPI supports loopback capture directly on default output device.
    #[cfg(target_os = "windows")]
    if let Some(out_device) = host.default_output_device() {
        if let Some(stream) = build_input_stream_for_device(&out_device, Arc::clone(&prod)) {
            return Some(stream);
        }
    }

    // macOS / Linux: check for virtual loopback or PipeWire/Pulse monitor input devices.
    if let Ok(devices) = host.input_devices() {
        for dev in devices {
            if let Ok(name) = dev.name() {
                let lower = name.to_lowercase();
                if lower.contains("blackhole")
                    || lower.contains("loopback")
                    || lower.contains("soundflower")
                    || lower.contains("monitor")
                {
                    if let Some(stream) = build_input_stream_for_device(&dev, Arc::clone(&prod)) {
                        return Some(stream);
                    }
                }
            }
        }
    }

    None
}

fn build_input_stream_for_device(
    device: &Device,
    prod: Arc<Mutex<ringbuf::HeapProd<f32>>>,
) -> Option<Stream> {
    let dev_name = device.name().unwrap_or_else(|_| "unknown".to_string());
    let default_cfg = match device.default_input_config() {
        Ok(c) => c,
        Err(e) => {
            eprintln!("[LiveScript Audio] Failed to query default config for '{dev_name}': {e}");
            return None;
        }
    };
    let channels = default_cfg.channels() as usize;
    let sample_rate = default_cfg.sample_rate().0;
    let sample_format = default_cfg.sample_format();
    let cfg: StreamConfig = default_cfg.into();

    let err_fn = |err| {
        eprintln!("[LiveScript Audio] cpal stream notice: {err}");
    };

    let stream_res = match sample_format {
        SampleFormat::F32 => device.build_input_stream(
            &cfg,
            move |data: &[f32], _| {
                let resampled = resample_to_16khz_mono(data, channels, sample_rate);
                if let Ok(mut p) = prod.try_lock() {
                    for s in resampled {
                        let _ = p.try_push(s);
                    }
                }
            },
            err_fn,
            None,
        ),
        SampleFormat::I16 => device.build_input_stream(
            &cfg,
            move |data: &[i16], _| {
                let floats: Vec<f32> = data.iter().map(|&s| s as f32 / 32768.0).collect();
                let resampled = resample_to_16khz_mono(&floats, channels, sample_rate);
                if let Ok(mut p) = prod.try_lock() {
                    for s in resampled {
                        let _ = p.try_push(s);
                    }
                }
            },
            err_fn,
            None,
        ),
        SampleFormat::I32 => device.build_input_stream(
            &cfg,
            move |data: &[i32], _| {
                let floats: Vec<f32> = data
                    .iter()
                    .map(|&s| (s as f64 / 2_147_483_648.0) as f32)
                    .collect();
                let resampled = resample_to_16khz_mono(&floats, channels, sample_rate);
                if let Ok(mut p) = prod.try_lock() {
                    for s in resampled {
                        let _ = p.try_push(s);
                    }
                }
            },
            err_fn,
            None,
        ),
        SampleFormat::U16 => device.build_input_stream(
            &cfg,
            move |data: &[u16], _| {
                let floats: Vec<f32> = data
                    .iter()
                    .map(|&s| (s as f32 - 32768.0) / 32768.0)
                    .collect();
                let resampled = resample_to_16khz_mono(&floats, channels, sample_rate);
                if let Ok(mut p) = prod.try_lock() {
                    for s in resampled {
                        let _ = p.try_push(s);
                    }
                }
            },
            err_fn,
            None,
        ),
        other => {
            eprintln!("[LiveScript Audio] Unsupported sample format {other:?} on '{dev_name}'");
            return None;
        }
    };

    let stream = match stream_res {
        Ok(s) => s,
        Err(e) => {
            eprintln!("[LiveScript Audio] Failed to build input stream on '{dev_name}': {e}");
            return None;
        }
    };

    if let Err(e) = stream.play() {
        eprintln!("[LiveScript Audio] Failed to start input stream on '{dev_name}': {e}");
        return None;
    }

    eprintln!(
        "[LiveScript Audio] Opened input device '{dev_name}' ({sample_rate} Hz, {channels} ch, {sample_format:?})"
    );
    Some(stream)
}

/// Downmixes interleaved multi-channel PCM to mono and linearly resamples to 16 kHz.
pub fn resample_to_16khz_mono(
    interleaved: &[f32],
    channels: usize,
    input_sample_rate: u32,
) -> Vec<f32> {
    if interleaved.is_empty() || channels == 0 || input_sample_rate == 0 {
        return Vec::new();
    }

    let frame_count = interleaved.len() / channels;
    if frame_count == 0 {
        return Vec::new();
    }

    let mut mono = Vec::with_capacity(frame_count);
    let inv_ch = 1.0 / channels as f32;
    for frame in interleaved.chunks_exact(channels) {
        let sum: f32 = frame.iter().copied().sum();
        mono.push(sum * inv_ch);
    }

    if input_sample_rate == TARGET_SAMPLE_RATE {
        return mono;
    }

    let ratio = input_sample_rate as f64 / TARGET_SAMPLE_RATE as f64;
    let out_len = ((frame_count as f64) / ratio).floor() as usize;
    if out_len == 0 {
        return Vec::new();
    }

    let mut out = Vec::with_capacity(out_len);
    for i in 0..out_len {
        let src_pos = i as f64 * ratio;
        let idx = src_pos.floor() as usize;
        let frac = (src_pos - idx as f64) as f32;
        let s0 = mono[idx];
        let s1 = if idx + 1 < mono.len() {
            mono[idx + 1]
        } else {
            s0
        };
        out.push(s0 + (s1 - s0) * frac);
    }
    out
}

pub fn mix_frames(source: AudioInputSource, mic: &[f32], sys: &[f32]) -> Vec<f32> {
    match source {
        AudioInputSource::Microphone => mic.to_vec(),
        AudioInputSource::SystemAudio => sys.to_vec(),
        AudioInputSource::Combined => {
            let max_len = mic.len().max(sys.len());
            if max_len == 0 {
                return Vec::new();
            }
            let mut out = Vec::with_capacity(max_len);
            for i in 0..max_len {
                let m = mic.get(i).copied().unwrap_or(0.0);
                let s = sys.get(i).copied().unwrap_or(0.0);
                out.push((m + s).clamp(-1.0, 1.0));
            }
            out
        }
        AudioInputSource::Adaptive => {
            let max_len = mic.len().max(sys.len());
            if max_len == 0 {
                return Vec::new();
            }
            // Echo-ducking for office meetings: when remote speaker audio (sys)
            // dominates, attenuate mic bleed to prevent double-voice reverb.
            let sys_rms = compute_rms(sys);
            let mic_rms = compute_rms(mic);
            let mic_gain = if sys_rms > 0.01 && sys_rms > mic_rms * 2.5 {
                0.2
            } else {
                1.0
            };
            let mut out = Vec::with_capacity(max_len);
            for i in 0..max_len {
                let m = mic.get(i).copied().unwrap_or(0.0) * mic_gain;
                let s = sys.get(i).copied().unwrap_or(0.0);
                out.push((m + s).clamp(-1.0, 1.0));
            }
            out
        }
    }
}

/// 1st-order 80 Hz high-pass filter at 16 kHz to strip DC offset, HVAC hum,
/// and laptop fan rumble before RMS gating and Whisper inference.
pub fn high_pass_80hz(samples: &mut [f32]) {
    const ALPHA: f32 = 0.969;
    let mut prev_x = 0.0f32;
    let mut prev_y = 0.0f32;
    for s in samples.iter_mut() {
        let x = *s;
        let y = ALPHA * (prev_y + x - prev_x);
        prev_x = x;
        prev_y = y;
        *s = y.clamp(-1.0, 1.0);
    }
}

pub fn compute_rms(samples: &[f32]) -> f32 {
    if samples.is_empty() {
        return 0.0;
    }
    let sum_sq: f32 = samples.iter().map(|&s| s * s).sum();
    (sum_sq / samples.len() as f32).sqrt()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resamples_48khz_stereo_to_16khz_mono() {
        // 480 stereo frames (10ms at 48kHz) -> 160 mono frames (10ms at 16kHz)
        let stereo = vec![0.5f32; 480 * 2];
        let out = resample_to_16khz_mono(&stereo, 2, 48_000);
        assert_eq!(out.len(), 160);
        assert!((out[0] - 0.5).abs() < 1e-4);
    }

    #[test]
    fn mixes_combined_frames_with_clamping_and_ringbuf() {
        let rb = HeapRb::<f32>::new(4_096);
        let (mut prod, mut cons) = rb.split();
        for _ in 0..1_600 {
            assert!(prod.try_push(0.75).is_ok());
        }
        let mut drained = Vec::new();
        while let Some(s) = cons.try_pop() {
            drained.push(s);
        }
        let mixed = mix_frames(AudioInputSource::Combined, &drained, &vec![0.75; 1_600]);
        assert_eq!(mixed.len(), 1_600);
        assert!((mixed[0] - 1.0).abs() < 1e-6);
    }

    #[test]
    fn zeroizes_transient_mixed_audio_buffer() {
        let mut mixed = mix_frames(AudioInputSource::Microphone, &[0.5f32; 320], &[]);
        mixed.zeroize();
        assert!(mixed.iter().all(|&s| s == 0.0));
    }

    #[test]
    fn high_pass_removes_dc_offset_and_adaptive_ducks_echo() {
        let mut dc = vec![0.25f32; 320];
        high_pass_80hz(&mut dc);
        assert!(dc.last().copied().unwrap_or(1.0).abs() < 0.05);

        let mic = vec![0.02f32; 160];
        let sys = vec![0.20f32; 160];
        let adaptive = mix_frames(AudioInputSource::Adaptive, &mic, &sys);
        // Mic (0.02 * 0.2 = 0.004) + sys (0.20) = 0.204
        assert!((adaptive[0] - 0.204).abs() < 1e-4);
    }
}

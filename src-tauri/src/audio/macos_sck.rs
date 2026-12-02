use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use ringbuf::traits::Producer;
use ringbuf::HeapProd;

use super::resample_to_16khz_mono;

type AudioCallback = extern "C" fn(
    samples: *const f32,
    frame_count: usize,
    channels: usize,
    sample_rate: u32,
    user_data: *mut c_void,
);

type ReleaseUserDataFn = extern "C" fn(user_data: *mut c_void);

extern "C" {
    fn livescript_sck_start(
        callback: AudioCallback,
        release_user_data: ReleaseUserDataFn,
        user_data: *mut c_void,
    ) -> *mut c_void;
    fn livescript_sck_stop(handle: *mut c_void);
    fn livescript_request_microphone_permission();
}

pub fn request_microphone_permission() {
    unsafe { livescript_request_microphone_permission() };
}

struct SckUserData {
    prod: Arc<Mutex<HeapProd<f32>>>,
    stopped: AtomicBool,
}

extern "C" fn sck_release_user_data(user_data: *mut c_void) {
    if !user_data.is_null() {
        // SAFETY: `user_data` was created with `Arc::into_raw` in `MacOSSckStream::start`
        // and is released exactly once when `LiveScriptSCKBridge` is deallocated (or on startup failure).
        unsafe { drop(Arc::from_raw(user_data as *const SckUserData)) };
    }
}

extern "C" fn sck_audio_trampoline(
    samples: *const f32,
    frame_count: usize,
    channels: usize,
    sample_rate: u32,
    user_data: *mut c_void,
) {
    if samples.is_null() || user_data.is_null() || frame_count == 0 || channels == 0 {
        return;
    }
    let data = unsafe { &*(user_data as *const SckUserData) };
    if data.stopped.load(Ordering::Acquire) {
        return;
    }
    let total = frame_count.saturating_mul(channels);
    let slice = unsafe { std::slice::from_raw_parts(samples, total) };
    let resampled = resample_to_16khz_mono(slice, channels, sample_rate);

    if let Ok(mut guard) = data.prod.try_lock() {
        for s in resampled {
            let _ = guard.try_push(s);
        }
    }
}

/// Manages a macOS ScreenCaptureKit audio stream.
///
/// Ownership & Teardown Lifecycle:
/// - `MacOSSckStream` holds one `Arc<SckUserData>` for setting `stopped = true` on drop.
/// - `LiveScriptSCKBridge` independently owns a second `Arc::into_raw` reference to `SckUserData`.
/// - On `Drop`, `stopped` is set to `true` (Acquire/Release) and `livescript_sck_stop` transfers
///   ownership of the bridge back to ARC and invokes `stopCaptureWithCompletionHandler:`.
/// - The completion handler retains `LiveScriptSCKBridge` until ScreenCaptureKit finishes stopping;
///   only in `-[LiveScriptSCKBridge dealloc]` is `sck_release_user_data` called to decrement the
///   `Arc` count, guaranteeing `SckUserData` outlives every possible callback.
pub struct MacOSSckStream {
    handle: *mut c_void,
    user_data: Arc<SckUserData>,
}

// `MacOSSckStream` manages an Objective-C `SCStream` bridged via `CFBridgingRetain`.
unsafe impl Send for MacOSSckStream {}

impl MacOSSckStream {
    pub fn start(prod: Arc<Mutex<HeapProd<f32>>>) -> Option<Self> {
        let user_data = Arc::new(SckUserData {
            prod,
            stopped: AtomicBool::new(false),
        });
        // Transfer one strong Arc reference to the Objective-C bridge.
        let raw_ptr = Arc::into_raw(Arc::clone(&user_data)) as *mut c_void;
        let handle =
            unsafe { livescript_sck_start(sck_audio_trampoline, sck_release_user_data, raw_ptr) };
        if handle.is_null() {
            // `livescript_sck_start` invokes `sck_release_user_data` whenever it returns NULL.
            return None;
        }
        Some(Self { handle, user_data })
    }
}

impl Drop for MacOSSckStream {
    fn drop(&mut self) {
        self.user_data.stopped.store(true, Ordering::Release);
        if !self.handle.is_null() {
            unsafe { livescript_sck_stop(self.handle) };
            self.handle = std::ptr::null_mut();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ringbuf::traits::Split;
    use ringbuf::HeapRb;

    #[test]
    fn sck_user_data_arc_release_is_balanced() {
        let rb = HeapRb::<f32>::new(64);
        let (prod, _cons) = rb.split();
        let data = Arc::new(SckUserData {
            prod: Arc::new(Mutex::new(prod)),
            stopped: AtomicBool::new(false),
        });
        assert_eq!(Arc::strong_count(&data), 1);

        let raw = Arc::into_raw(Arc::clone(&data)) as *mut c_void;
        assert_eq!(Arc::strong_count(&data), 2);

        // Simulate callback while stopped is true — must be a safe no-op.
        data.stopped.store(true, Ordering::Release);
        let sample = [0.5f32; 2];
        sck_audio_trampoline(sample.as_ptr(), 1, 2, 48_000, raw);

        // Release Objective-C owned reference.
        sck_release_user_data(raw);
        assert_eq!(Arc::strong_count(&data), 1);
    }
}

use std::ffi::c_void;

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct MacOSNotchInfo {
    pub has_hardware_notch: bool,
    pub notch_x: f64,
    pub notch_y: f64,
    pub notch_width: f64,
    pub notch_height: f64,
    pub screen_width: f64,
    pub screen_height: f64,
    pub safe_area_top: f64,
}

extern "C" {
    fn livescript_detect_primary_notch() -> MacOSNotchInfo;
    fn livescript_configure_macos_overlay(ns_window_ptr: *mut c_void);
    fn livescript_update_macos_hit_test(
        ns_window_ptr: *mut c_void,
        bx: f64,
        by: f64,
        bw: f64,
        bh: f64,
    );
}

pub fn detect_primary_notch() -> MacOSNotchInfo {
    unsafe { livescript_detect_primary_notch() }
}

/// Configures the macOS `NSWindow` for transparent overlay behavior.
///
/// # Safety
/// `ns_window_ptr` must be a valid non-null pointer to an `NSWindow` instance.
pub unsafe fn configure_macos_overlay(ns_window_ptr: *mut c_void) {
    livescript_configure_macos_overlay(ns_window_ptr);
}

/// Performs native AppKit hit-testing on the main queue and toggles `ignoresMouseEvents`.
///
/// # Safety
/// `ns_window_ptr` must be a valid non-null pointer to an `NSWindow` instance.
pub unsafe fn update_macos_hit_test(
    ns_window_ptr: *mut c_void,
    bx: f64,
    by: f64,
    bw: f64,
    bh: f64,
) {
    livescript_update_macos_hit_test(ns_window_ptr, bx, by, bw, bh);
}

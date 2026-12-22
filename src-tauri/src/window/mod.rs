#[cfg(target_os = "macos")]
pub mod macos_notch;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use serde::{Deserialize, Serialize};
use tauri::{LogicalPosition, LogicalSize, PhysicalPosition, WebviewWindow};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct NotchGeometry {
    pub has_hardware_notch: bool,
    pub notch_width: f64,
    pub notch_height: f64,
    pub screen_width: f64,
    pub screen_height: f64,
    pub is_wayland_gnome_fallback: bool,
}

#[derive(Debug, Clone, Copy, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PillBounds {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// Shared state tracking the active visible pill bounding box in window-logical coordinates
/// so clicks outside the pill pass straight through to underlying meeting windows.
pub struct ClickThroughController {
    active_pill: Mutex<PillBounds>,
    last_ignored: AtomicBool,
}

impl Default for ClickThroughController {
    fn default() -> Self {
        Self::new()
    }
}

impl ClickThroughController {
    pub fn new() -> Self {
        Self {
            active_pill: Mutex::new(PillBounds {
                x: 100.0,
                y: 0.0,
                width: 440.0,
                height: 44.0,
            }),
            last_ignored: AtomicBool::new(false),
        }
    }

    pub fn update_bounds(&self, bounds: PillBounds) {
        if let Ok(mut guard) = self.active_pill.lock() {
            *guard = bounds;
        }
    }

    pub fn set_ignore(&self, window: &WebviewWindow, ignore: bool) {
        let prev = self.last_ignored.swap(ignore, Ordering::AcqRel);
        if prev != ignore {
            let _ = window.set_ignore_cursor_events(ignore);
        }
    }

    pub fn start_cursor_watcher(self: &Arc<Self>, window: WebviewWindow) {
        let controller = Arc::clone(self);
        let _ = std::thread::Builder::new()
            .name("livescript-hit-test".to_string())
            .spawn(move || loop {
                std::thread::sleep(Duration::from_millis(40));
                if !window.is_visible().unwrap_or(false) {
                    continue;
                }
                let bounds = controller
                    .active_pill
                    .lock()
                    .map(|g| *g)
                    .unwrap_or_default();

                if bounds.width <= 0.0 || bounds.height <= 0.0 {
                    continue;
                }

                #[cfg(target_os = "macos")]
                {
                    if let Ok(ns_win) = window.ns_window() {
                        unsafe {
                            macos_notch::update_macos_hit_test(
                                ns_win,
                                bounds.x,
                                bounds.y,
                                bounds.width,
                                bounds.height,
                            );
                        }
                    }
                    continue;
                }

                #[cfg(not(target_os = "macos"))]
                {
                    let Ok(cursor) = window.cursor_position() else {
                        continue;
                    };
                    let Ok(win_pos) = window.outer_position() else {
                        continue;
                    };
                    let scale = window
                        .current_monitor()
                        .ok()
                        .flatten()
                        .map(|m| m.scale_factor())
                        .or_else(|| window.scale_factor().ok())
                        .filter(|s| s.is_finite() && *s > 0.0)
                        .unwrap_or(1.0);

                    let rel_x = (cursor.x - win_pos.x as f64) / scale;
                    let rel_y = (cursor.y - win_pos.y as f64) / scale;

                    if !rel_x.is_finite() || !rel_y.is_finite() {
                        continue;
                    }

                    let margin = 10.0;
                    let inside = rel_x >= bounds.x - margin
                        && rel_x <= bounds.x + bounds.width + margin
                        && rel_y >= bounds.y - margin
                        && rel_y <= bounds.y + bounds.height + margin;

                    controller.set_ignore(&window, !inside);
                }
            });
    }
}

/// Configures OS-specific top-center overlay positioning, window flags, and notch geometry.
pub fn configure_overlay_window(window: &WebviewWindow) -> NotchGeometry {
    let container_width: f64 = 640.0;
    let container_height: f64 = 460.0;
    let _ = window.set_size(LogicalSize::new(container_width, container_height));

    #[cfg(target_os = "macos")]
    {
        if let Ok(ns_win) = window.ns_window() {
            unsafe { macos_notch::configure_macos_overlay(ns_win) };
        }
        let info = macos_notch::detect_primary_notch();
        let x = ((info.screen_width - container_width) / 2.0).max(0.0);
        // Position cleanly below the hardware notch so nothing is hidden behind the camera.
        let y = if info.has_hardware_notch {
            info.safe_area_top + 6.0
        } else {
            28.0
        };
        let _ = window.set_position(LogicalPosition::new(x, y));

        NotchGeometry {
            has_hardware_notch: info.has_hardware_notch,
            notch_width: info.notch_width,
            notch_height: info.notch_height,
            screen_width: info.screen_width,
            screen_height: info.screen_height,
            is_wayland_gnome_fallback: false,
        }
    }

    #[cfg(target_os = "windows")]
    {
        apply_windows_overlay_styles(window);
        let (screen_w, screen_h) = position_top_center_physical(window);
        return NotchGeometry {
            has_hardware_notch: false,
            notch_width: 210.0,
            notch_height: 32.0,
            screen_width: screen_w,
            screen_height: screen_h,
            is_wayland_gnome_fallback: false,
        };
    }

    #[cfg(target_os = "linux")]
    {
        let is_gnome_wayland = is_gnome_wayland_session();
        if !is_gnome_wayland && is_wayland_session() {
            apply_linux_layer_shell(window);
        }
        let (screen_w, screen_h) = position_top_center_physical(window);
        return NotchGeometry {
            has_hardware_notch: false,
            notch_width: 210.0,
            notch_height: 32.0,
            screen_width: screen_w,
            screen_height: screen_h,
            is_wayland_gnome_fallback: is_gnome_wayland,
        };
    }

    #[cfg(not(any(target_os = "macos", target_os = "windows", target_os = "linux")))]
    {
        let (screen_w, screen_h) = position_top_center_physical(window);
        NotchGeometry {
            has_hardware_notch: false,
            notch_width: 210.0,
            notch_height: 32.0,
            screen_width: screen_w,
            screen_height: screen_h,
            is_wayland_gnome_fallback: false,
        }
    }
}

#[allow(dead_code)]
fn position_top_center_physical(window: &WebviewWindow) -> (f64, f64) {
    let Ok(Some(monitor)) = window.primary_monitor() else {
        return (1440.0, 900.0);
    };
    let scale = monitor.scale_factor();
    let monitor_pos = monitor.position();
    let monitor_size = monitor.size();
    let win_size = window.outer_size().unwrap_or_default();

    let centered_x =
        monitor_pos.x + ((monitor_size.width as i32 - win_size.width as i32) / 2).max(0);
    let top_y = monitor_pos.y;
    let _ = window.set_position(PhysicalPosition::new(centered_x, top_y));

    (
        monitor_size.width as f64 / scale,
        monitor_size.height as f64 / scale,
    )
}

#[cfg(target_os = "windows")]
fn apply_windows_overlay_styles(window: &WebviewWindow) {
    use windows_sys::Win32::Foundation::HWND;
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        GetWindowLongPtrW, SetWindowLongPtrW, SetWindowPos, GWL_EXSTYLE, HWND_TOPMOST,
        SWP_NOACTIVATE, SWP_NOMOVE, SWP_NOSIZE, WS_EX_TOOLWINDOW, WS_EX_TOPMOST,
    };

    if let Ok(hwnd_raw) = window.hwnd() {
        let hwnd = hwnd_raw.0 as HWND;
        unsafe {
            let ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
            let new_style = ex_style | (WS_EX_TOOLWINDOW as isize) | (WS_EX_TOPMOST as isize);
            SetWindowLongPtrW(hwnd, GWL_EXSTYLE, new_style);
            SetWindowPos(
                hwnd,
                HWND_TOPMOST,
                0,
                0,
                0,
                0,
                SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE,
            );
        }
    }
}

#[cfg(target_os = "linux")]
fn is_wayland_session() -> bool {
    std::env::var_os("WAYLAND_DISPLAY").is_some()
        || std::env::var("XDG_SESSION_TYPE")
            .map(|v| v.eq_ignore_ascii_case("wayland"))
            .unwrap_or(false)
}

#[cfg(target_os = "linux")]
fn is_gnome_wayland_session() -> bool {
    is_wayland_session()
        && std::env::var("XDG_CURRENT_DESKTOP")
            .map(|v| v.to_uppercase().contains("GNOME"))
            .unwrap_or(false)
}

#[cfg(target_os = "linux")]
fn apply_linux_layer_shell(window: &WebviewWindow) {
    use gtk_layer_shell::{Edge, Layer, LayerShell};

    if let Ok(gtk_win) = window.gtk_window() {
        gtk_win.init_layer_shell();
        gtk_win.set_layer(Layer::Overlay);
        gtk_win.set_anchor(Edge::Top, true);
        gtk_win.set_exclusive_zone(-1);
    }
}

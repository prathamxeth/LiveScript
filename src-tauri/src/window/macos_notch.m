#import <AppKit/AppKit.h>

typedef struct {
    bool has_hardware_notch;
    double notch_x;
    double notch_y;
    double notch_width;
    double notch_height;
    double screen_width;
    double screen_height;
    double safe_area_top;
} MacOSNotchInfo;

MacOSNotchInfo livescript_detect_primary_notch(void) {
    MacOSNotchInfo info = {false, 0, 0, 210.0, 32.0, 1440.0, 900.0, 0.0};

    NSScreen *screen = [NSScreen mainScreen];
    if (!screen) {
        NSArray<NSScreen *> *screens = [NSScreen screens];
        if (screens.count > 0) {
            screen = screens.firstObject;
        }
    }
    if (!screen) {
        return info;
    }

    NSRect frame = screen.frame;
    info.screen_width = frame.size.width;
    info.screen_height = frame.size.height;

    if (@available(macOS 12.0, *)) {
        CGFloat topInset = screen.safeAreaInsets.top;
        NSRect leftArea = screen.auxiliaryTopLeftArea;
        NSRect rightArea = screen.auxiliaryTopRightArea;

        info.safe_area_top = topInset;

        if (topInset > 0.0 && !NSIsEmptyRect(leftArea) && !NSIsEmptyRect(rightArea) &&
            rightArea.origin.x > NSMaxX(leftArea)) {
            CGFloat notchWidth = rightArea.origin.x - NSMaxX(leftArea);
            info.has_hardware_notch = true;
            info.notch_x = NSMaxX(leftArea);
            info.notch_y = NSMaxY(frame) - topInset;
            info.notch_width = notchWidth;
            info.notch_height = topInset;
            return info;
        }
    }

    info.has_hardware_notch = false;
    info.notch_width = 210.0;
    info.notch_height = 32.0;
    info.notch_x = frame.origin.x + (frame.size.width - info.notch_width) / 2.0;
    info.notch_y = NSMaxY(frame) - 44.0;
    return info;
}

void livescript_configure_macos_overlay(void *ns_window_ptr) {
    if (!ns_window_ptr) {
        return;
    }
    NSWindow *window = (__bridge NSWindow *)ns_window_ptr;
    void (^applyConfig)(void) = ^{
        window.level = NSStatusWindowLevel + 1;
        window.opaque = NO;
        window.backgroundColor = [NSColor clearColor];
        window.hasShadow = NO;
        window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary |
                                    NSWindowCollectionBehaviorStationary |
                                    NSWindowCollectionBehaviorIgnoresCycle;
        window.hidesOnDeactivate = NO;
        // Keep the live translation HUD private during Zoom/Teams screen sharing.
        window.sharingType = NSWindowSharingNone;
    };
    if ([NSThread isMainThread]) {
        applyConfig();
    } else {
        dispatch_async(dispatch_get_main_queue(), applyConfig);
    }
}

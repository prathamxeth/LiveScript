#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#import <objc/runtime.h>
#include <unistd.h>

static BOOL livescript_canBecomeKeyWindow(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static BOOL livescript_canBecomeMainWindow(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static void livescript_enable_key_window_for_class(Class cls) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        class_replaceMethod(cls, @selector(canBecomeKeyWindow), (IMP)livescript_canBecomeKeyWindow, "B@:");
        class_replaceMethod(cls, @selector(canBecomeMainWindow), (IMP)livescript_canBecomeMainWindow, "B@:");
    });
}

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
        livescript_enable_key_window_for_class([window class]);
        window.level = NSStatusWindowLevel + 1;
        window.opaque = NO;
        window.backgroundColor = [NSColor clearColor];
        window.hasShadow = NO;
        window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary |
                                    NSWindowCollectionBehaviorStationary |
                                    NSWindowCollectionBehaviorIgnoresCycle;
        window.hidesOnDeactivate = NO;
        window.acceptsMouseMovedEvents = YES;
        // Allow screenshots by default; switches to NSWindowSharingNone during active calls.
        window.sharingType = NSWindowSharingReadOnly;
    };
    if ([NSThread isMainThread]) {
        applyConfig();
    } else {
        dispatch_async(dispatch_get_main_queue(), applyConfig);
    }
}

static BOOL livescript_other_app_using_mic(void) {
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 14) {
        AudioObjectPropertyAddress listAddr = {
            kAudioHardwarePropertyProcessObjectList,
            kAudioObjectPropertyScopeGlobal,
            kAudioObjectPropertyElementMain
        };
        UInt32 dataSize = 0;
        if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &listAddr, 0, NULL, &dataSize) != noErr || dataSize == 0) {
            return NO;
        }
        UInt32 count = dataSize / sizeof(AudioObjectID);
        AudioObjectID *procIDs = (AudioObjectID *)malloc(dataSize);
        if (!procIDs) {
            return NO;
        }
        BOOL otherUsingMic = NO;
        if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &listAddr, 0, NULL, &dataSize, procIDs) == noErr) {
            pid_t selfPid = getpid();
            AudioObjectPropertyAddress pidAddr = {
                kAudioProcessPropertyPID,
                kAudioObjectPropertyScopeGlobal,
                kAudioObjectPropertyElementMain
            };
            AudioObjectPropertyAddress inputAddr = {
                kAudioProcessPropertyIsRunningInput,
                kAudioObjectPropertyScopeGlobal,
                kAudioObjectPropertyElementMain
            };
            for (UInt32 i = 0; i < count; i++) {
                pid_t pid = 0;
                UInt32 pidSize = sizeof(pid);
                if (AudioObjectGetPropertyData(procIDs[i], &pidAddr, 0, NULL, &pidSize, &pid) != noErr || pid == selfPid) {
                    continue;
                }
                UInt32 isRunningInput = 0;
                UInt32 inputSize = sizeof(isRunningInput);
                if (AudioObjectGetPropertyData(procIDs[i], &inputAddr, 0, NULL, &inputSize, &isRunningInput) == noErr && isRunningInput != 0) {
                    otherUsingMic = YES;
                    break;
                }
            }
        }
        free(procIDs);
        return otherUsingMic;
    }
    return NO;
}

void livescript_update_macos_hit_test(void *ns_window_ptr, double bx, double by, double bw, double bh) {
    if (!ns_window_ptr || bw <= 0.0 || bh <= 0.0) {
        return;
    }
    NSWindow *window = (__bridge NSWindow *)ns_window_ptr;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!window.isVisible) {
            return;
        }
        static CFAbsoluteTime lastCallCheck = 0.0;
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - lastCallCheck >= 0.5) {
            lastCallCheck = now;
            NSWindowSharingType desired = livescript_other_app_using_mic()
                ? NSWindowSharingNone
                : NSWindowSharingReadOnly;
            if (window.sharingType != desired) {
                window.sharingType = desired;
            }
        }
        NSPoint screenPt = [NSEvent mouseLocation];
        NSRect frame = window.frame;
        double relX = screenPt.x - frame.origin.x;
        double relY = (frame.origin.y + frame.size.height) - screenPt.y;
        double margin = 24.0;
        BOOL inside = (relX >= bx - margin && relX <= bx + bw + margin &&
                       relY >= by - margin && relY <= by + bh + margin);
        BOOL shouldIgnore = !inside;
        if (window.ignoresMouseEvents != shouldIgnore) {
            window.ignoresMouseEvents = shouldIgnore;
        }
        if (inside) {
            if (!window.isKeyWindow) {
                [window makeKeyAndOrderFront:nil];
            }
            if (!NSApp.isActive) {
                [NSApp activateIgnoringOtherApps:YES];
            }
        }
    });
}

#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdatomic.h>
#include <stdlib.h>

typedef void (*LiveScriptAudioCallback)(
    const float *samples,
    size_t frame_count,
    size_t channels,
    uint32_t sample_rate,
    void *user_data
);

typedef void (*LiveScriptReleaseUserData)(void *user_data);

API_AVAILABLE(macos(13.0))
@interface LiveScriptSCKBridge : NSObject <SCStreamDelegate, SCStreamOutput> {
    atomic_bool _stopped;
}
@property (nonatomic, strong) SCStream *stream;
@property (nonatomic, strong) dispatch_queue_t audioQueue;
@property (nonatomic, assign) LiveScriptAudioCallback callback;
@property (nonatomic, assign) LiveScriptReleaseUserData releaseUserData;
@property (nonatomic, assign) void *userData;
@end

@implementation LiveScriptSCKBridge

- (instancetype)initWithCallback:(LiveScriptAudioCallback)callback
                 releaseUserData:(LiveScriptReleaseUserData)releaseUserData
                        userData:(void *)userData {
    self = [super init];
    if (self) {
        _callback = callback;
        _releaseUserData = releaseUserData;
        _userData = userData;
        atomic_init(&_stopped, false);
        _audioQueue = dispatch_queue_create("com.livescript.sckAudioQueue", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc {
    atomic_store(&_stopped, true);
    _callback = NULL;
    if (_releaseUserData && _userData) {
        _releaseUserData(_userData);
    }
    _userData = NULL;
    _releaseUserData = NULL;
}

- (void)startCapture {
    __weak typeof(self) weakSelf = self;
    [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent * _Nullable content, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || atomic_load(&strongSelf->_stopped) || error || !content) {
            return;
        }

        CGDirectDisplayID mainID = CGMainDisplayID();
        SCDisplay *targetDisplay = nil;
        for (SCDisplay *d in content.displays) {
            if (d.displayID == mainID) {
                targetDisplay = d;
                break;
            }
        }
        if (!targetDisplay && content.displays.count > 0) {
            targetDisplay = content.displays.firstObject;
        }
        if (!targetDisplay) {
            return;
        }

        NSString *ownBundle = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.antigravity.livescript";
        NSMutableArray<SCRunningApplication *> *excluded = [NSMutableArray array];
        pid_t currentPid = [[NSProcessInfo processInfo] processIdentifier];
        for (SCRunningApplication *app in content.applications) {
            if (app.processID == currentPid || [app.bundleIdentifier isEqualToString:ownBundle]) {
                [excluded addObject:app];
            }
        }

        SCContentFilter *filter = [[SCContentFilter alloc] initWithDisplay:targetDisplay
                                                      excludingApplications:excluded
                                                          exceptingWindows:@[]];

        SCStreamConfiguration *config = [[SCStreamConfiguration alloc] init];
        config.capturesAudio = YES;
        config.excludesCurrentProcessAudio = YES;
        config.sampleRate = 48000;
        config.channelCount = 2;
        config.width = 2;
        config.height = 2;
        config.minimumFrameInterval = CMTimeMake(1, 1);

        SCStream *stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:strongSelf];
        NSError *addErr = nil;
        [stream addStreamOutput:strongSelf type:SCStreamOutputTypeAudio sampleHandlerQueue:strongSelf.audioQueue error:&addErr];
        if (addErr || atomic_load(&strongSelf->_stopped)) {
            return;
        }

        strongSelf.stream = stream;
        [stream startCaptureWithCompletionHandler:^(NSError * _Nullable startErr) {
            if (startErr) {
                NSLog(@"[LiveScript SCK] startCapture notice: %@", startErr.localizedDescription);
                if (strongSelf.stream == stream) {
                    strongSelf.stream = nil;
                }
            }
        }];
    }];
}

- (void)stopCapture {
    if (atomic_exchange(&_stopped, true)) {
        return;
    }
    SCStream *s = self.stream;
    self.stream = nil;
    if (s) {
        // Capture `self` strongly so `LiveScriptSCKBridge` (and its retained Rust `Arc<SckUserData>`)
        // cannot be deallocated until ScreenCaptureKit finishes stopping and drains callbacks.
        [s stopCaptureWithCompletionHandler:^(NSError * _Nullable error) {
            (void)error;
            (void)self;
        }];
    }
}

- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer ofType:(SCStreamOutputType)type {
    (void)stream;
    @autoreleasepool {
        if (atomic_load(&_stopped) || type != SCStreamOutputTypeAudio || !CMSampleBufferIsValid(sampleBuffer)) {
            return;
        }

        CMFormatDescriptionRef fmt = CMSampleBufferGetFormatDescription(sampleBuffer);
        if (!fmt) return;
        const AudioStreamBasicDescription *asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt);
        if (!asbd || asbd->mChannelsPerFrame == 0 || asbd->mChannelsPerFrame > 16) return;

        CMItemCount numFrames = CMSampleBufferGetNumSamples(sampleBuffer);
        if (numFrames <= 0 || numFrames > 65536) return;

        size_t bufferListSizeNeeded = 0;
        CMBlockBufferRef blockBuffer = NULL;
        OSStatus sizeStatus = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            &bufferListSizeNeeded,
            NULL,
            0,
            NULL,
            NULL,
            kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            &blockBuffer
        );
        if (sizeStatus != noErr && sizeStatus != kCMSampleBufferError_ArrayTooSmall) {
            if (blockBuffer) CFRelease(blockBuffer);
            return;
        }
        if (bufferListSizeNeeded < sizeof(AudioBufferList) || bufferListSizeNeeded > (1024 * 1024)) {
            if (blockBuffer) CFRelease(blockBuffer);
            return;
        }

        AudioBufferList *abl = (AudioBufferList *)malloc(bufferListSizeNeeded);
        if (!abl) {
            if (blockBuffer) CFRelease(blockBuffer);
            return;
        }

        OSStatus status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            NULL,
            abl,
            bufferListSizeNeeded,
            NULL,
            NULL,
            kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            &blockBuffer
        );

        if (status == noErr && (asbd->mFormatFlags & kAudioFormatFlagIsFloat) != 0) {
            size_t channels = (size_t)asbd->mChannelsPerFrame;
            uint32_t sampleRate = (uint32_t)asbd->mSampleRate;
            BOOL isNonInterleaved = (asbd->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;

            if (!isNonInterleaved && abl->mNumberBuffers >= 1 && abl->mBuffers[0].mData) {
                uint32_t byteSize = abl->mBuffers[0].mDataByteSize;
                if (byteSize >= sizeof(float) * channels && (byteSize % sizeof(float)) == 0) {
                    const float *data = (const float *)abl->mBuffers[0].mData;
                    size_t availableFrames = (size_t)byteSize / (sizeof(float) * channels);
                    size_t frames = (size_t)numFrames < availableFrames ? (size_t)numFrames : availableFrames;
                    if (frames > 0 && self.callback) {
                        self.callback(data, frames, channels, sampleRate, self.userData);
                    }
                }
            } else if (isNonInterleaved && abl->mNumberBuffers >= channels) {
                size_t frames = (size_t)numFrames;
                if (frames <= SIZE_MAX / (channels * sizeof(float))) {
                    size_t allocBytes = frames * channels * sizeof(float);
                    float *interleaved = (float *)malloc(allocBytes);
                    if (interleaved) {
                        for (size_t f = 0; f < frames; f++) {
                            for (size_t c = 0; c < channels; c++) {
                                const float *chData = (const float *)abl->mBuffers[c].mData;
                                uint32_t byteSize = abl->mBuffers[c].mDataByteSize;
                                size_t chFrames = ((byteSize % sizeof(float)) == 0) ? ((size_t)byteSize / sizeof(float)) : 0;
                                interleaved[f * channels + c] = (chData && f < chFrames) ? chData[f] : 0.0f;
                            }
                        }
                        if (self.callback) {
                            self.callback(interleaved, frames, channels, sampleRate, self.userData);
                        }
                        memset(interleaved, 0, allocBytes);
                        free(interleaved);
                    }
                }
            }
        }

        free(abl);
        if (blockBuffer) {
            CFRelease(blockBuffer);
        }
    }
}

- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    (void)stream;
    (void)error;
}

@end

void *livescript_sck_start(LiveScriptAudioCallback callback,
                           LiveScriptReleaseUserData release_user_data,
                           void *user_data) {
    if (@available(macOS 13.0, *)) {
        LiveScriptSCKBridge *bridge = [[LiveScriptSCKBridge alloc] initWithCallback:callback
                                                                    releaseUserData:release_user_data
                                                                           userData:user_data];
        if (!bridge) {
            if (release_user_data && user_data) {
                release_user_data(user_data);
            }
            return NULL;
        }
        [bridge startCapture];
        return (void *)CFBridgingRetain(bridge);
    }
    if (release_user_data && user_data) {
        release_user_data(user_data);
    }
    return NULL;
}

void livescript_sck_stop(void *handle) {
    if (!handle) return;
    if (@available(macOS 13.0, *)) {
        LiveScriptSCKBridge *bridge = (__bridge_transfer LiveScriptSCKBridge *)handle;
        [bridge stopCapture];
    }
}

void livescript_request_microphone_permission(void) {
    @autoreleasepool {
        AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
        const char *label = "Unknown";
        switch (status) {
            case AVAuthorizationStatusAuthorized:
                label = "Authorized";
                break;
            case AVAuthorizationStatusDenied:
                label = "Denied";
                break;
            case AVAuthorizationStatusRestricted:
                label = "Restricted";
                break;
            case AVAuthorizationStatusNotDetermined:
                label = "NotDetermined";
                break;
        }
        NSLog(@"[LiveScript TCC] Microphone authorization status: %s", label);

        if (status == AVAuthorizationStatusNotDetermined) {
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted) {
                NSLog(@"[LiveScript TCC] Microphone access prompt result: %s", granted ? "Granted" : "Denied");
            }];
        }
    }
}

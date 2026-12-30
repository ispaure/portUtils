#import "CUCallPause.h"

#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <AVFAudio/AVFAudio.h>
#import <UIKit/UIKit.h>
#endif

@implementation CUCallPause {
    BOOL _started;
}

+ (CUCallPause *)shared {
    static CUCallPause *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [CUCallPause new]; });
    return shared;
}

- (void)setTaken:(BOOL)taken held:(BOOL)held {
    if (_soundTaken == taken && _held == held) return;
    _soundTaken = taken;
    _held = held;
    if (self.changed) self.changed(self);
}

- (void)noteSoundTaken { [self setTaken:YES held:YES]; }
- (void)noteSoundReturned { [self setTaken:NO held:_held]; }
- (void)noteAppBecameActive { [self setTaken:NO held:NO]; }
- (void)goOn { [self setTaken:_soundTaken held:NO]; }

#if TARGET_OS_IPHONE
// Any other reason than a call's (0, "another session was activated") is no reason to stop.
static BOOL IsCall(NSInteger reason) { return reason == 0; }

- (void)observe:(NSNotificationName)name with:(void (^)(CUCallPause *pause, NSDictionary *info))handler {
    __weak CUCallPause *weakSelf = self;
    [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
        // Later: it may come on another thread, or while the session is being changed.
        dispatch_async(dispatch_get_main_queue(), ^{
            CUCallPause *pause = weakSelf;
            if (pause) handler(pause, note.userInfo ?: @{});
        });
    }];
}

- (void)start {
    if (_started) return;
    _started = YES;
    // iOS 27 has notices of its own for this. The older one may come beside them, which changes nothing.
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270000
    if (@available(iOS 27.0, *)) {
        [self observe:AVAudioSessionDidBecomeInactiveNotification with:^(CUCallPause *pause, NSDictionary *info) {
            AVAudioSessionDeactivationContext *context = info[AVAudioSessionDeactivationContextKey];
            if (context.source != AVAudioSessionDeactivationSourceSystem) return;   // the port closed it
            AVAudioSessionInterruptionContext *interruption = context.interruptionContext;
            if (interruption && IsCall((NSInteger)interruption.reason)) [pause noteSoundTaken];
        }];
        [self observe:AVAudioSessionResumptionRecommendationNotification with:^(CUCallPause *pause, NSDictionary *info) {
            (void)info;
            [pause noteSoundReturned];
        }];
    }
#endif
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [self observe:AVAudioSessionInterruptionNotification with:^(CUCallPause *pause, NSDictionary *info) {
        NSNumber *type = info[AVAudioSessionInterruptionTypeKey];
        if (!type) return;
        if (type.unsignedIntegerValue != AVAudioSessionInterruptionTypeBegan) return [pause noteSoundReturned];
        if (IsCall([info[AVAudioSessionInterruptionReasonKey] integerValue])) [pause noteSoundTaken];
    }];
#pragma clang diagnostic pop
    __weak CUCallPause *weakSelf = self;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil
                                                usingBlock:^(NSNotification *note) { (void)note; [weakSelf noteAppBecameActive]; }];
}
#else
- (void)start { _started = YES; }
#endif

@end

// Touch-screen haptics. See include/CUTouchHaptics.h.
#import "CUTouchHaptics.h"

#import <CoreHaptics/CoreHaptics.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

#include <math.h>

#define CUImpactStyleCount 5u

// Maximum through Core Haptics: a transient at full strength, its sharpness
// keeping the style's character, then a low-sharpness continuous body. A single
// transient cannot go past the actuator's peak, but a tap feels stronger the
// longer it lasts, up to a few hundred milliseconds: the body adds that energy
// while staying short enough to read as one tap.
static const float CUBodySharpness = .15f;
static const NSTimeInterval CUSampleWait = .3;   // playSample waits this long for the engine

static float CUTransientSharpness(CUTouchImpactStyle style) {
    switch (style) {
        case CU_TOUCH_IMPACT_MEDIUM: return .45f;
        case CU_TOUCH_IMPACT_HEAVY: return .35f;
        case CU_TOUCH_IMPACT_SOFT: return .2f;
        case CU_TOUCH_IMPACT_RIGID: return .85f;
        case CU_TOUCH_IMPACT_LIGHT:
        default: return .55f;
    }
}

static NSTimeInterval CUBodySeconds(CUTouchImpactStyle style) {
    switch (style) {
        case CU_TOUCH_IMPACT_MEDIUM: return .04;
        case CU_TOUCH_IMPACT_HEAVY: return .06;
        default: return .025;
    }
}

static CHHapticEventParameter *CUParameter(CHHapticEventParameterID parameter, float value) {
    return [[CHHapticEventParameter alloc] initWithParameterID:parameter value:value];
}

// One tap: a transient at `time`, then a body of `body` seconds (0: none).
static void CUAddTap(NSMutableArray<CHHapticEvent *> *events, NSTimeInterval time, float intensity, float sharpness,
                     NSTimeInterval body, float bodyIntensity) {
    [events addObject:[[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticTransient
        parameters:@[CUParameter(CHHapticEventParameterIDHapticIntensity, intensity),
                     CUParameter(CHHapticEventParameterIDHapticSharpness, sharpness)]
        relativeTime:time]];
    if (body <= 0) return;
    [events addObject:[[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous
        parameters:@[CUParameter(CHHapticEventParameterIDHapticIntensity, bodyIntensity),
                     CUParameter(CHHapticEventParameterIDHapticSharpness, CUBodySharpness)]
        relativeTime:time duration:body]];
}

static bool CUEngineSupported(void) {
    static bool supported;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        supported = !NSProcessInfo.processInfo.isMacCatalystApp && CHHapticEngine.capabilitiesForHardware.supportsHaptics;
    });
    return supported;
}

// Saves `strength` under the shared key; returns whether the saved value changed. Any thread.
static BOOL CUSaveStrength(CUTouchHapticStrength strength) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    const BOOL changed = ![defaults objectForKey:CUTouchHapticsStrengthKey] || CUTouchHapticsStoredStrength() != strength;
    if (changed) [defaults setInteger:strength forKey:CUTouchHapticsStrengthKey];
    return changed;
}

static void CUPostStrengthChange(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:CUTouchHapticsStrengthDidChangeNotification object:nil];
}

@interface CUTouchHaptics ()
- (void)applyStrength:(CUTouchHapticStrength)strength;
@end

static UIImpactFeedbackStyle CUUIKitImpactStyle(CUTouchImpactStyle style) {
    switch (style) {
        case CU_TOUCH_IMPACT_MEDIUM: return UIImpactFeedbackStyleMedium;
        case CU_TOUCH_IMPACT_HEAVY: return UIImpactFeedbackStyleHeavy;
        case CU_TOUCH_IMPACT_SOFT: return UIImpactFeedbackStyleSoft;
        case CU_TOUCH_IMPACT_RIGID: return UIImpactFeedbackStyleRigid;
        case CU_TOUCH_IMPACT_LIGHT:
        default: return UIImpactFeedbackStyleLight;
    }
}

@implementation CUTouchHaptics {
    UIImpactFeedbackGenerator *_impacts[CUImpactStyleCount];
    UISelectionFeedbackGenerator *_selection;
    UINotificationFeedbackGenerator *_notification;
    CHHapticEngine *_engine;   // while Maximum is chosen
    BOOL _engineStarting, _engineRunning;
    CFTimeInterval _engineRetryAt, _sampleRequested;
    NSMutableDictionary<NSString *, id<CHHapticPatternPlayer>> *_players;
    id _defaultsObserver, _foregroundObserver;
}

+ (BOOL)available {
    return CUTouchHapticsAvailable();
}

+ (CUTouchHaptics *)shared {
    static CUTouchHaptics *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [CUTouchHaptics new]; });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _enabled = YES;
        _prefersViewAttachedGenerators = YES;
        _players = [NSMutableDictionary dictionary];
        _strength = CUTouchHapticsStoredStrength();
        __weak CUTouchHaptics *weakSelf = self;
        _defaultsObserver = [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                (void)note;
                [weakSelf applyStrength:CUTouchHapticsStoredStrength()];
            }];
        _foregroundObserver = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                (void)note;
                [weakSelf updateEngine];
            }];
        [self updateEngine];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:_defaultsObserver];
    [NSNotificationCenter.defaultCenter removeObserver:_foregroundObserver];
    [_engine stopWithCompletionHandler:nil];
}

#pragma mark Strength

- (void)setStrength:(CUTouchHapticStrength)strength {
    strength = cu_touch_strength_from_value(strength);
    const BOOL changed = CUSaveStrength(strength);
    [self applyStrength:strength];
    if (changed) CUPostStrengthChange();
}

- (void)applyStrength:(CUTouchHapticStrength)strength {
    if (_strength == strength) return;
    _strength = strength;
    [self updateEngine];
}

- (void)setEnabled:(BOOL)enabled {
    if (_enabled == enabled) return;
    _enabled = enabled;
    [self updateEngine];
}

- (BOOL)wantsEngine {
    return _enabled && _strength == CU_TOUCH_STRENGTH_MAXIMUM && CUEngineSupported();
}

// The engine runs while Maximum is chosen (no auto-shutdown, so the first tap
// after a pause is not late) and stops when it is not.
- (void)updateEngine {
    if (![self wantsEngine]) {
        [_engine stopWithCompletionHandler:nil];
        _engine = nil;
        [self clearPlayback];
        return;
    }
    if (!_engine) {
        if (CACurrentMediaTime() < _engineRetryAt) return;
        CHHapticEngine *engine = [[CHHapticEngine alloc] initAndReturnError:nil];
        if (!engine) {
            _engineRetryAt = CACurrentMediaTime() + 1;
            return;
        }
        engine.playsHapticsOnly = YES;
        engine.autoShutdownEnabled = NO;
        __weak CUTouchHaptics *weakSelf = self;
        __weak CHHapticEngine *weakEngine = engine;
        void (^invalidate)(void) = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                CUTouchHaptics *haptics = weakSelf;
                if (haptics && weakEngine && haptics->_engine == weakEngine) [haptics clearPlayback];
            });
        };
        engine.stoppedHandler = ^(CHHapticEngineStoppedReason reason) {
            (void)reason;
            invalidate();
        };
        engine.resetHandler = invalidate;
        _engine = engine;
    }
    [self startEngine];
}

- (void)clearPlayback {
    _engineStarting = _engineRunning = NO;
    [_players removeAllObjects];
}

- (void)startEngine {
    if (!_engine || _engineRunning || _engineStarting || CACurrentMediaTime() < _engineRetryAt) return;
    _engineStarting = YES;
    CHHapticEngine *engine = _engine;
    __weak CUTouchHaptics *weakSelf = self;
    [engine startWithCompletionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            CUTouchHaptics *haptics = weakSelf;
            if (!haptics || haptics->_engine != engine) return;
            haptics->_engineStarting = NO;
            haptics->_engineRunning = error == nil;
            if (error) haptics->_engineRetryAt = CACurrentMediaTime() + 1;
            if (haptics->_sampleRequested > 0) {
                haptics->_sampleRequested = 0;
                [haptics impact:CU_TOUCH_IMPACT_MEDIUM intensity:-1];
            }
        });
    }];
}

// Plays a pattern through the engine; NO when it is not running (the caller falls back).
- (BOOL)playPattern:(NSString *)key events:(void (^)(NSMutableArray<CHHapticEvent *> *events))build {
    if (![self wantsEngine]) return NO;
    if (!_engineRunning) {
        [self updateEngine];
        return NO;
    }
    id<CHHapticPatternPlayer> player = _players[key];
    if (!player) {
        NSMutableArray<CHHapticEvent *> *events = [NSMutableArray array];
        build(events);
        CHHapticPattern *pattern = [[CHHapticPattern alloc] initWithEvents:events parameters:@[] error:nil];
        player = pattern ? [_engine createPlayerWithPattern:pattern error:nil] : nil;
        if (!player) return NO;
        _players[key] = player;
    }
    return [player startAtTime:CHHapticTimeImmediate error:nil];
}

- (void)playSample {
    if (!_enabled) return;
    if ([self wantsEngine] && !_engineRunning) {
        // Wait for the engine, then play; past the wait, play the fallback instead.
        const CFTimeInterval requested = CACurrentMediaTime();
        _sampleRequested = requested;
        [self updateEngine];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(CUSampleWait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (self->_sampleRequested != requested) return;
            self->_sampleRequested = 0;
            [self impact:CU_TOUCH_IMPACT_MEDIUM intensity:-1];
        });
        return;
    }
    [self impact:CU_TOUCH_IMPACT_MEDIUM intensity:-1];
}

#pragma mark Generators

- (void)dropGenerators {
    for (NSUInteger i = 0; i < CUImpactStyleCount; ++i) _impacts[i] = nil;
    _selection = nil;
    _notification = nil;
}

- (void)setView:(UIView *)view {
    if (_view == view) return;
    _view = view;
    [self dropGenerators];
}

- (void)setPrefersViewAttachedGenerators:(BOOL)prefers {
    if (_prefersViewAttachedGenerators == prefers) return;
    _prefersViewAttachedGenerators = prefers;
    [self dropGenerators];
}

- (UIView *)attachmentView {
    return _prefersViewAttachedGenerators ? _view : nil;
}

- (UIImpactFeedbackGenerator *)impactGenerator:(CUTouchImpactStyle)style {
    const NSUInteger index = (NSUInteger)style < CUImpactStyleCount ? (NSUInteger)style : 0;
    if (!_impacts[index]) {
        UIView *view = [self attachmentView];
        const UIImpactFeedbackStyle uiStyle = CUUIKitImpactStyle((CUTouchImpactStyle)index);
        if (@available(iOS 17.5, *)) {
            if (view) _impacts[index] = [UIImpactFeedbackGenerator feedbackGeneratorWithStyle:uiStyle forView:view];
        }
        if (!_impacts[index]) _impacts[index] = [[UIImpactFeedbackGenerator alloc] initWithStyle:uiStyle];
    }
    return _impacts[index];
}

- (UISelectionFeedbackGenerator *)selectionGenerator {
    if (!_selection) {
        UIView *view = [self attachmentView];
        if (@available(iOS 17.5, *)) {
            if (view) _selection = [UISelectionFeedbackGenerator feedbackGeneratorForView:view];
        }
        if (!_selection) _selection = [UISelectionFeedbackGenerator new];
    }
    return _selection;
}

- (UINotificationFeedbackGenerator *)notificationGenerator {
    if (!_notification) {
        UIView *view = [self attachmentView];
        if (@available(iOS 17.5, *)) {
            if (view) _notification = [UINotificationFeedbackGenerator feedbackGeneratorForView:view];
        }
        if (!_notification) _notification = [UINotificationFeedbackGenerator new];
    }
    return _notification;
}

- (void)prepare {
    if (!_enabled) return;
    [[self impactGenerator:cu_touch_strength_style(CU_TOUCH_IMPACT_LIGHT, _strength)] prepare];
    if (_strength == CU_TOUCH_STRENGTH_NORMAL) [[self selectionGenerator] prepare];
    else [[self impactGenerator:CU_TOUCH_IMPACT_RIGID] prepare];
    if ([self wantsEngine]) [self updateEngine];
}

- (void)impact:(CUTouchImpactStyle)style {
    [self impact:style intensity:-1];
}

// A UIKit impact as given (Normal's path).
- (void)playImpact:(CUTouchImpactStyle)style intensity:(float)intensity {
    UIImpactFeedbackGenerator *generator = [self impactGenerator:style];
    if (intensity < 0) [generator impactOccurred];
    else [generator impactOccurredWithIntensity:intensity > 1 ? 1 : intensity];
    [generator prepare];
}

- (void)impact:(CUTouchImpactStyle)style intensity:(float)intensity {
    if (!_enabled) return;
    const CUTouchHapticStrength strength = _strength;
    if (intensity == 0 && strength != CU_TOUCH_STRENGTH_NORMAL) return;   // silent stays silent
    if (strength == CU_TOUCH_STRENGTH_MAXIMUM) {
        const CUTouchImpactStyle shape = (NSUInteger)style < CUImpactStyleCount ? style : CU_TOUCH_IMPACT_LIGHT;
        const float body = cu_touch_strength_intensity(intensity, strength);
        NSString *key = [NSString stringWithFormat:@"impact %d %d", (int)shape, (int)lroundf(body * 20)];
        if ([self playPattern:key events:^(NSMutableArray<CHHapticEvent *> *events) {
                CUAddTap(events, 0, 1, CUTransientSharpness(shape), CUBodySeconds(shape), body);
            }]) return;
    }
    [self playImpact:cu_touch_strength_style(style, strength) intensity:cu_touch_strength_intensity(intensity, strength)];
}

- (void)selection {
    if (!_enabled) return;
    CUTouchImpactStyle style;
    float intensity;
    if (!cu_touch_strength_selection(_strength, &style, &intensity)) {
        UISelectionFeedbackGenerator *generator = [self selectionGenerator];
        [generator selectionChanged];
        [generator prepare];
        return;
    }
    // A bare transient: quick ticks on a wheel stay apart.
    if (_strength == CU_TOUCH_STRENGTH_MAXIMUM && [self playPattern:@"selection" events:^(NSMutableArray<CHHapticEvent *> *events) {
            CUAddTap(events, 0, 1, .6f, 0, 0);
        }]) return;
    [self playImpact:style intensity:intensity];
}

- (void)notify:(CUTouchNotificationType)type {
    if (!_enabled) return;
    if (_strength == CU_TOUCH_STRENGTH_NORMAL) {
        const UINotificationFeedbackType uiType = type == CU_TOUCH_NOTIFY_WARNING ? UINotificationFeedbackTypeWarning :
            type == CU_TOUCH_NOTIFY_ERROR ? UINotificationFeedbackTypeError : UINotificationFeedbackTypeSuccess;
        UINotificationFeedbackGenerator *generator = [self notificationGenerator];
        [generator notificationOccurred:uiType];
        [generator prepare];
        return;
    }
    if (_strength == CU_TOUCH_STRENGTH_MAXIMUM &&
        [self playPattern:[NSString stringWithFormat:@"notify %d", (int)type] events:^(NSMutableArray<CHHapticEvent *> *events) {
            CUTouchBeat rhythm[3];
            const int taps = cu_touch_notify_beats(type, rhythm);
            for (int i = 0; i < taps; ++i)
                CUAddTap(events, rhythm[i].time, rhythm[i].intensity, .5f, .03, rhythm[i].intensity);
        }]) return;
    CUTouchBeat beats[3];
    const int count = cu_touch_notify_beats(type, beats);
    // The rhythm in heavy UIKit impacts (twice as strong at Maximum, so full ones).
    const CUTouchHapticStrength strength = _strength;
    for (int i = 0; i < count; ++i) {
        const float intensity = strength == CU_TOUCH_STRENGTH_MAXIMUM ? 1.f : beats[i].intensity;
        if (beats[i].time <= 0) {
            [self playImpact:CU_TOUCH_IMPACT_HEAVY intensity:intensity];
            continue;
        }
        __weak CUTouchHaptics *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(beats[i].time * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CUTouchHaptics *haptics = weakSelf;
            if (haptics.enabled) [haptics playImpact:CU_TOUCH_IMPACT_HEAVY intensity:intensity];
        });
    }
}
@end

static void CURunOnMain(dispatch_block_t block) {
    if (NSThread.isMainThread) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

void CUTouchHapticsSetEnabled(bool enabled) {
    CURunOnMain(^{ CUTouchHaptics.shared.enabled = enabled; });
}

void CUTouchHapticsPrepare(void) {
    CURunOnMain(^{ [CUTouchHaptics.shared prepare]; });
}

void CUTouchHapticsImpact(CUTouchImpactStyle style, float intensity) {
    CURunOnMain(^{ [CUTouchHaptics.shared impact:style intensity:intensity]; });
}

void CUTouchHapticsSelection(void) {
    CURunOnMain(^{ [CUTouchHaptics.shared selection]; });
}

void CUTouchHapticsNotify(CUTouchNotificationType type) {
    CURunOnMain(^{ [CUTouchHaptics.shared notify:type]; });
}

void CUTouchHapticsSetStrength(CUTouchHapticStrength strength) {
    strength = cu_touch_strength_from_value(strength);
    const BOOL changed = CUSaveStrength(strength);   // saved at once, so CUTouchHapticsCurrentStrength sees it
    CURunOnMain(^{
        [CUTouchHaptics.shared applyStrength:strength];
        if (changed) CUPostStrengthChange();
    });
}

CUTouchHapticStrength CUTouchHapticsCurrentStrength(void) {
    return CUTouchHapticsStoredStrength();
}

bool CUTouchHapticsAvailable(void) {
#if TARGET_OS_SIMULATOR
    // The Simulator has no engine; a simulated iPhone still shows what an iPhone offers.
    return [NSProcessInfo.processInfo.environment[@"SIMULATOR_MODEL_IDENTIFIER"] hasPrefix:@"iPhone"];
#else
    return CUEngineSupported();
#endif
}

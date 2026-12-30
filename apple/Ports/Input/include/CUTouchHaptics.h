// Touch-screen haptics: prepared UIKit feedback generators behind a C API.
// For example, a light impact for HUD buttons (intensity .45) and a full one
// for a selection wheel. On iOS 17.5+ generators can be attached to a view
// (the modern path, so feedback follows the view's window and scene); set
// prefersViewAttachedGenerators = NO to force the older generators.
// Devices without a Taptic Engine (iPads) silently do nothing.
// The C API may be called from any thread (off-main calls are dispatched
// asynchronously to main).
//
// Strength: the player's choice of Normal (the feel above), Strong or Maximum,
// under one defaults key for every app (CUTouchHapticsStrengthKey), amplifies
// every impact, selection and notification the module plays, for devices whose
// taps feel faint. UIKit's intensity stops at 1, so:
// - Strong raises each impact one style towards heavy (light and soft to medium,
//   medium and rigid to heavy) and its intensity by half; selection ticks become
//   a rigid impact; notifications become their rhythm in heavy impacts.
// - Maximum plays through Core Haptics: the strongest transient, then a short,
//   low-sharpness continuous body that carries more energy than any single tap can.
//   Selection ticks stay a bare transient, so quick ticks stay apart. The engine
//   runs while Maximum is chosen; until it is up, and on hardware without Core
//   Haptics, Maximum plays heavy UIKit impacts at double intensity.
// Normal plays exactly what the module played before strengths existed.
#ifndef CU_TOUCH_HAPTICS_H
#define CU_TOUCH_HAPTICS_H

#include "CUInputBase.h"

CU_EXTERN_C_BEGIN
CU_INPUT_ASSUME_NONNULL_BEGIN

typedef enum CUTouchImpactStyle {
    CU_TOUCH_IMPACT_LIGHT = 0,
    CU_TOUCH_IMPACT_MEDIUM = 1,
    CU_TOUCH_IMPACT_HEAVY = 2,
    CU_TOUCH_IMPACT_SOFT = 3,
    CU_TOUCH_IMPACT_RIGID = 4
} CUTouchImpactStyle;

typedef enum CUTouchNotificationType {
    CU_TOUCH_NOTIFY_SUCCESS = 0,
    CU_TOUCH_NOTIFY_WARNING = 1,
    CU_TOUCH_NOTIFY_ERROR = 2
} CUTouchNotificationType;

// Stored values: keep them.
typedef enum CUTouchHapticStrength {
    CU_TOUCH_STRENGTH_NORMAL = 0,
    CU_TOUCH_STRENGTH_STRONG = 1,
    CU_TOUCH_STRENGTH_MAXIMUM = 2
} CUTouchHapticStrength;

CU_EXPORT void CUTouchHapticsSetEnabled(bool enabled);
// Prepare the generators ahead of a likely interaction (lowers latency).
CU_EXPORT void CUTouchHapticsPrepare(void);
// intensity in 0..1; a negative intensity plays the style's default.
CU_EXPORT void CUTouchHapticsImpact(CUTouchImpactStyle style, float intensity);
CU_EXPORT void CUTouchHapticsSelection(void);
CU_EXPORT void CUTouchHapticsNotify(CUTouchNotificationType type);
// Saves the player's strength under CUTouchHapticsStrengthKey and applies it.
CU_EXPORT void CUTouchHapticsSetStrength(CUTouchHapticStrength strength);
// The saved strength (Normal when unset or unreadable). Any thread.
CU_EXPORT CUTouchHapticStrength CUTouchHapticsCurrentStrength(void);
// True on a device with a Taptic Engine (an iPhone), and in a Simulator of one,
// so settings screens can be checked there; false on iPads and Macs. Any thread.
CU_EXPORT bool CUTouchHapticsAvailable(void);

// The strength rules, as pure C (host-testable).

// A stored number as a strength: Normal unless it is one of the three.
static inline CUTouchHapticStrength cu_touch_strength_from_value(long value) {
    return value == CU_TOUCH_STRENGTH_STRONG ? CU_TOUCH_STRENGTH_STRONG :
        value == CU_TOUCH_STRENGTH_MAXIMUM ? CU_TOUCH_STRENGTH_MAXIMUM : CU_TOUCH_STRENGTH_NORMAL;
}

// The UIKit style an impact plays at a strength.
static inline CUTouchImpactStyle cu_touch_strength_style(CUTouchImpactStyle style, CUTouchHapticStrength strength) {
    if (strength == CU_TOUCH_STRENGTH_MAXIMUM) return CU_TOUCH_IMPACT_HEAVY;
    if (strength != CU_TOUCH_STRENGTH_STRONG) return style;
    return style == CU_TOUCH_IMPACT_LIGHT || style == CU_TOUCH_IMPACT_SOFT ? CU_TOUCH_IMPACT_MEDIUM : CU_TOUCH_IMPACT_HEAVY;
}

// The UIKit intensity an impact plays at a strength: x1, x1.5 or x2, at most 1.
// A negative intensity (the style's default) stays negative; at Maximum it is 1.
static inline float cu_touch_strength_intensity(float intensity, CUTouchHapticStrength strength) {
    if (strength == CU_TOUCH_STRENGTH_NORMAL) return intensity;
    if (intensity < 0) return strength == CU_TOUCH_STRENGTH_MAXIMUM ? 1.f : intensity;
    const float scaled = intensity * (strength == CU_TOUCH_STRENGTH_MAXIMUM ? 2.f : 1.5f);
    return scaled > 1.f ? 1.f : scaled;
}

// What a selection tick plays through UIKit at Strong (and at Maximum without
// Core Haptics): false at Normal, which keeps the selection generator.
static inline bool cu_touch_strength_selection(CUTouchHapticStrength strength, CUTouchImpactStyle *style,
                                               float *intensity) {
    if (strength == CU_TOUCH_STRENGTH_NORMAL) return false;
    *style = CU_TOUCH_IMPACT_RIGID;
    *intensity = strength == CU_TOUCH_STRENGTH_MAXIMUM ? 1.f : .8f;
    return true;
}

// One tap of a notification's rhythm: seconds after the first, and its intensity.
typedef struct CUTouchBeat {
    float time;
    float intensity;
} CUTouchBeat;

// The rhythm of a notification at Strong and Maximum, close to UIKit's: success
// rises in two taps, warning falls in two, error is three quick ones. Returns the
// number of beats (at most 3, so `beats` has room for 3).
static inline int cu_touch_notify_beats(CUTouchNotificationType type, CUTouchBeat *beats) {
    switch (type) {
        case CU_TOUCH_NOTIFY_WARNING:
            beats[0].time = 0;
            beats[0].intensity = 1.f;
            beats[1].time = .15f;
            beats[1].intensity = .7f;
            return 2;
        case CU_TOUCH_NOTIFY_ERROR:
            beats[0].time = 0;
            beats[0].intensity = 1.f;
            beats[1].time = .08f;
            beats[1].intensity = .85f;
            beats[2].time = .16f;
            beats[2].intensity = 1.f;
            return 3;
        case CU_TOUCH_NOTIFY_SUCCESS:
        default:
            beats[0].time = 0;
            beats[0].intensity = .7f;
            beats[1].time = .1f;
            beats[1].intensity = 1.f;
            return 2;
    }
}

CU_INPUT_ASSUME_NONNULL_END
CU_EXTERN_C_END

#ifdef __OBJC__
#import <Foundation/Foundation.h>

@class UIView;

NS_ASSUME_NONNULL_BEGIN

// The player's strength: an NSNumber of a CUTouchHapticStrength in the standard
// user defaults, the same key in every app; Normal unless they choose another.
#define CUTouchHapticsStrengthKey @"CUTouchHapticsStrength"

// Posted (object nil, main thread) after a new strength is saved.
#define CUTouchHapticsStrengthDidChangeNotification @"CUTouchHapticsStrengthDidChange"

static inline CUTouchHapticStrength CUTouchHapticsStoredStrength(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:CUTouchHapticsStrengthKey];
    return [value isKindOfClass:NSNumber.class] ? cu_touch_strength_from_value([value longValue]) :
        CU_TOUCH_STRENGTH_NORMAL;
}

// Main thread only.
@interface CUTouchHaptics : NSObject
@property(class, nonatomic, readonly) CUTouchHaptics *shared;
// See CUTouchHapticsAvailable.
@property(class, nonatomic, readonly) BOOL available;
@property(nonatomic) BOOL enabled; // YES.
// Modern path switch (iOS 17.5+): attach generators to `view`. YES.
@property(nonatomic) BOOL prefersViewAttachedGenerators;
// Changing the view recreates the generators.
@property(nonatomic, weak, nullable) UIView *view;
// Follows CUTouchHapticsStrengthKey: read when the object is created and again
// whenever the defaults change. Setting it saves the key and posts
// CUTouchHapticsStrengthDidChangeNotification.
@property(nonatomic) CUTouchHapticStrength strength;
- (void)prepare;
- (void)impact:(CUTouchImpactStyle)style;
- (void)impact:(CUTouchImpactStyle)style intensity:(float)intensity;
- (void)selection;
- (void)notify:(CUTouchNotificationType)type;
// A medium impact at the current strength, for a settings screen that just
// changed it. At Maximum it waits for the engine to start (up to .3 s) rather
// than play the fallback, so the player feels what play will feel like.
- (void)playSample;
@end

NS_ASSUME_NONNULL_END
#endif

#endif

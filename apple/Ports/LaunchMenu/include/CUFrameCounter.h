// A frame counter over the game: how many frames a second it really hands to the screen.
//
// - "Show frame rate" (CUFrameCounterKey, a Bool in the standard user defaults,
//   off unless the player turns it on) is the player's switch. CULauncher shows it
//   in a Frame Rate section of "Display & Sound" for an app whose delegate returns
//   YES from launcherShowsFrameCounterSetting:.
// - The app calls CUFrameCounterFrame once for each frame it presents, and
//   CUFrameCounterShow with the view over the game when play starts. The counter
//   then follows the switch by itself, also when it changes during play.
//
// The number counts frames handed over, so a game that draws the same picture
// twice counts it twice.
#ifndef CU_FRAME_COUNTER_H
#define CU_FRAME_COUNTER_H

#include "CUPortsBase.h"

CU_EXTERN_C_BEGIN

// One frame was presented. Any thread; costs an atomic add while the counter is hidden.
CU_EXPORT void CUFrameCounterFrame(void);

// The frames a second for `frames` presented over `seconds`, rounded; 0 for no time.
static inline int CUFrameCounterRate(unsigned frames, double seconds) {
    return seconds > 0 ? (int)(frames / seconds + 0.5) : 0;
}

CU_EXTERN_C_END

#ifdef __OBJC__
#import <Foundation/Foundation.h>

@class UIView;

NS_ASSUME_NONNULL_BEGIN

#define CUFrameCounterKey @"CUFrameCounter"

// Posted (object nil) after CULauncher saves a new choice for CUFrameCounterKey.
#define CUFrameCounterDidChangeNotification @"CUFrameCounterDidChange"

// The player's choice: off unless they turned it on.
static inline BOOL CUFrameCounterEnabled(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:CUFrameCounterKey];
    return [value isKindOfClass:NSNumber.class] && [value boolValue];
}

// Main thread. Puts the counter over `host`, hidden while the player's switch is
// off, and takes it out of an earlier host; nil only takes it out. It sits at the
// top of the safe area, left of the middle: clear of a camera at a corner or at
// the centre, and of a game's own centred messages. It never takes a touch.
// Returns the counter, for an app that places it elsewhere with its own constraints.
CU_EXPORT UIView *_Nullable CUFrameCounterShow(UIView *_Nullable host);

NS_ASSUME_NONNULL_END
#endif

#endif

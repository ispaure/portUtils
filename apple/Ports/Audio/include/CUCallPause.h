// A call, an alarm or Siri takes the sound from a game. When iOS shows it only as a banner the app stays active, so
// nothing else pauses the game: this tells the port to hold it, and when it may go on.
//
//   soundTaken   something else has the sound: keep the game's output closed
//   held         the game should stand still: from the moment the sound was taken until the player goes on
//
// The end of a call does not let the game go on by itself, as the player may still be busy: show that it is paused
// (the game's own pause menu, or a card) and call goOn at their tap or button. Coming back to the app is such a
// choice too, and also ends a call whose end iOS never reported; it does not promise one.
//
// Main thread. Interruptions that are no reason to stop (headphones unplugged, a muted microphone, the notice iOS
// kept from before the app was suspended) are left out.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CUCallPause : NSObject

@property (class, nonatomic, readonly) CUCallPause *shared;

@property (nonatomic, readonly) BOOL soundTaken;
@property (nonatomic, readonly) BOOL held;
// Called on the main thread after either changed. Set it before start.
@property (nonatomic, copy, nullable) void (^changed)(CUCallPause *pause);

// Follows the app's audio session from here on. Once; does nothing where there is no audio session (a Mac program).
- (void)start;

// The player goes on: held ends. The sound stays closed while something else has it. Call it as play starts as well,
// so that a call during the launcher does not hold the game.
- (void)goOn;

// What start's observers report. For ports that watch the session themselves, and for tests.
- (void)noteSoundTaken;
- (void)noteSoundReturned;
- (void)noteAppBecameActive;

@end

NS_ASSUME_NONNULL_END

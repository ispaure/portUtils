// The rules of CUCallPause, without an audio session.
#import "CUCallPause.h"

static int failures = 0;
static void Expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

int main(void) {
    @autoreleasepool {
        CUCallPause *pause = [CUCallPause new];
        __block int changes = 0;
        pause.changed = ^(CUCallPause *now) { (void)now; ++changes; };
        [pause start];
        Expect(!pause.held && !pause.soundTaken && !changes, "nothing at first");

        [pause noteSoundTaken];
        Expect(pause.held && pause.soundTaken && changes == 1, "a call holds the game and has the sound");
        [pause noteSoundTaken];
        Expect(changes == 1, "the same notice twice counts once");
        [pause noteSoundReturned];
        Expect(pause.held && !pause.soundTaken && changes == 2, "its end gives the sound back, and the game waits");
        [pause goOn];
        Expect(!pause.held && changes == 3, "the player goes on");
        [pause goOn];
        Expect(changes == 3, "going on twice counts once");

        [pause noteSoundTaken];
        [pause goOn];
        Expect(!pause.held && pause.soundTaken, "going on during a call leaves the sound with it");
        [pause noteSoundReturned];
        Expect(!pause.held && !pause.soundTaken, "and its end does not hold the game again");

        [pause noteSoundTaken];
        [pause noteAppBecameActive];
        Expect(!pause.held && !pause.soundTaken, "coming back ends a call whose end was never reported");
        [pause noteSoundReturned];
        Expect(!pause.held && !pause.soundTaken, "a late end changes nothing");
    }
    return failures != 0;
}

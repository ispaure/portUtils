// Host test for CUFrameCounter.h's rules (the rate and the player's switch).
#import "CUFrameCounter.h"
#include <stdio.h>

#define CHECK(condition) do { if (!(condition)) { fprintf(stderr, "line %d: %s\n", __LINE__, #condition); return 1; } } while (0)

int main(void) {
    @autoreleasepool {
        CHECK(CUFrameCounterRate(30, 0.5) == 60);
        CHECK(CUFrameCounterRate(60, 0.5) == 120);
        CHECK(CUFrameCounterRate(30, 0.504) == 60);
        CHECK(CUFrameCounterRate(1, 4) == 0);
        CHECK(CUFrameCounterRate(10, 0) == 0);

        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults removeObjectForKey:CUFrameCounterKey];
        CHECK(!CUFrameCounterEnabled());
        [defaults setBool:YES forKey:CUFrameCounterKey];
        CHECK(CUFrameCounterEnabled());
        [defaults setObject:@"yes" forKey:CUFrameCounterKey];
        CHECK(!CUFrameCounterEnabled());
        [defaults removeObjectForKey:CUFrameCounterKey];
    }
    return 0;
}

// Host test for CUTouchHaptics.h's strength rules (styles, intensities, selection
// ticks, notification rhythms) and the player's saved strength.
#import "CUTouchHaptics.h"
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); failures++; } } while (0)

static const CUTouchImpactStyle styles[] = {CU_TOUCH_IMPACT_LIGHT, CU_TOUCH_IMPACT_MEDIUM, CU_TOUCH_IMPACT_HEAVY,
                                            CU_TOUCH_IMPACT_SOFT, CU_TOUCH_IMPACT_RIGID};

int main(void) {
    @autoreleasepool {
        // Stored values, which every app shares: keep them.
        CHECK(CU_TOUCH_STRENGTH_NORMAL == 0 && CU_TOUCH_STRENGTH_STRONG == 1 && CU_TOUCH_STRENGTH_MAXIMUM == 2);
        CHECK(cu_touch_strength_from_value(0) == CU_TOUCH_STRENGTH_NORMAL);
        CHECK(cu_touch_strength_from_value(1) == CU_TOUCH_STRENGTH_STRONG);
        CHECK(cu_touch_strength_from_value(2) == CU_TOUCH_STRENGTH_MAXIMUM);
        CHECK(cu_touch_strength_from_value(3) == CU_TOUCH_STRENGTH_NORMAL);
        CHECK(cu_touch_strength_from_value(-1) == CU_TOUCH_STRENGTH_NORMAL);

        // Normal plays exactly what it is asked to.
        for (size_t i = 0; i < sizeof styles / sizeof *styles; ++i)
            CHECK(cu_touch_strength_style(styles[i], CU_TOUCH_STRENGTH_NORMAL) == styles[i]);
        CHECK(cu_touch_strength_intensity(.45f, CU_TOUCH_STRENGTH_NORMAL) == .45f);
        CHECK(cu_touch_strength_intensity(-1, CU_TOUCH_STRENGTH_NORMAL) == -1);
        CHECK(cu_touch_strength_intensity(0, CU_TOUCH_STRENGTH_NORMAL) == 0);
        CUTouchImpactStyle style = CU_TOUCH_IMPACT_SOFT;
        float intensity = -5;
        CHECK(!cu_touch_strength_selection(CU_TOUCH_STRENGTH_NORMAL, &style, &intensity));
        CHECK(style == CU_TOUCH_IMPACT_SOFT && intensity == -5);   // untouched

        // Strong: one style towards heavy, half as strong again, at most 1.
        CHECK(cu_touch_strength_style(CU_TOUCH_IMPACT_LIGHT, CU_TOUCH_STRENGTH_STRONG) == CU_TOUCH_IMPACT_MEDIUM);
        CHECK(cu_touch_strength_style(CU_TOUCH_IMPACT_SOFT, CU_TOUCH_STRENGTH_STRONG) == CU_TOUCH_IMPACT_MEDIUM);
        CHECK(cu_touch_strength_style(CU_TOUCH_IMPACT_MEDIUM, CU_TOUCH_STRENGTH_STRONG) == CU_TOUCH_IMPACT_HEAVY);
        CHECK(cu_touch_strength_style(CU_TOUCH_IMPACT_RIGID, CU_TOUCH_STRENGTH_STRONG) == CU_TOUCH_IMPACT_HEAVY);
        CHECK(cu_touch_strength_style(CU_TOUCH_IMPACT_HEAVY, CU_TOUCH_STRENGTH_STRONG) == CU_TOUCH_IMPACT_HEAVY);
        CHECK(cu_touch_strength_intensity(.4f, CU_TOUCH_STRENGTH_STRONG) > .59f &&
              cu_touch_strength_intensity(.4f, CU_TOUCH_STRENGTH_STRONG) < .61f);
        CHECK(cu_touch_strength_intensity(.8f, CU_TOUCH_STRENGTH_STRONG) == 1);
        CHECK(cu_touch_strength_intensity(-1, CU_TOUCH_STRENGTH_STRONG) < 0);   // the raised style's default
        CHECK(cu_touch_strength_intensity(0, CU_TOUCH_STRENGTH_STRONG) == 0);   // silent stays silent
        CHECK(cu_touch_strength_selection(CU_TOUCH_STRENGTH_STRONG, &style, &intensity));
        CHECK(style == CU_TOUCH_IMPACT_RIGID && intensity == .8f);

        // Maximum (the UIKit fallback): heavy, twice as strong, the default at full.
        for (size_t i = 0; i < sizeof styles / sizeof *styles; ++i)
            CHECK(cu_touch_strength_style(styles[i], CU_TOUCH_STRENGTH_MAXIMUM) == CU_TOUCH_IMPACT_HEAVY);
        CHECK(cu_touch_strength_intensity(.3f, CU_TOUCH_STRENGTH_MAXIMUM) == .6f);
        CHECK(cu_touch_strength_intensity(.45f, CU_TOUCH_STRENGTH_MAXIMUM) == .9f);
        CHECK(cu_touch_strength_intensity(.6f, CU_TOUCH_STRENGTH_MAXIMUM) == 1);
        CHECK(cu_touch_strength_intensity(-1, CU_TOUCH_STRENGTH_MAXIMUM) == 1);
        CHECK(cu_touch_strength_selection(CU_TOUCH_STRENGTH_MAXIMUM, &style, &intensity));
        CHECK(style == CU_TOUCH_IMPACT_RIGID && intensity == 1);

        // Each strength is at least as strong as the one below it.
        for (int step = 0; step <= 20; ++step) {
            const float value = step / 20.f;
            CHECK(cu_touch_strength_intensity(value, CU_TOUCH_STRENGTH_STRONG) >= value);
            CHECK(cu_touch_strength_intensity(value, CU_TOUCH_STRENGTH_MAXIMUM) >=
                  cu_touch_strength_intensity(value, CU_TOUCH_STRENGTH_STRONG));
        }

        // Notification rhythms: success rises, warning falls, error is three quick taps.
        CUTouchBeat beats[3];
        CHECK(cu_touch_notify_beats(CU_TOUCH_NOTIFY_SUCCESS, beats) == 2);
        CHECK(beats[0].time == 0 && beats[1].time > 0 && beats[0].intensity < beats[1].intensity);
        CHECK(cu_touch_notify_beats(CU_TOUCH_NOTIFY_WARNING, beats) == 2);
        CHECK(beats[0].time == 0 && beats[1].time > 0 && beats[0].intensity > beats[1].intensity);
        CHECK(cu_touch_notify_beats(CU_TOUCH_NOTIFY_ERROR, beats) == 3);
        CHECK(beats[0].time == 0 && beats[1].time > beats[0].time && beats[2].time > beats[1].time);
        CHECK(beats[2].time < .25f);   // all within a quarter second
        for (int type = CU_TOUCH_NOTIFY_SUCCESS; type <= CU_TOUCH_NOTIFY_ERROR; ++type) {
            const int count = cu_touch_notify_beats((CUTouchNotificationType)type, beats);
            for (int i = 0; i < count; ++i) CHECK(beats[i].intensity > 0 && beats[i].intensity <= 1);
        }

        // The player's choice: Normal when unset or unreadable, else what they saved.
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        id saved = [defaults objectForKey:CUTouchHapticsStrengthKey];
        CHECK([CUTouchHapticsStrengthKey isEqualToString:@"CUTouchHapticsStrength"]);
        [defaults removeObjectForKey:CUTouchHapticsStrengthKey];
        CHECK(CUTouchHapticsStoredStrength() == CU_TOUCH_STRENGTH_NORMAL);
        [defaults setInteger:CU_TOUCH_STRENGTH_MAXIMUM forKey:CUTouchHapticsStrengthKey];
        CHECK(CUTouchHapticsStoredStrength() == CU_TOUCH_STRENGTH_MAXIMUM);
        [defaults setInteger:CU_TOUCH_STRENGTH_STRONG forKey:CUTouchHapticsStrengthKey];
        CHECK(CUTouchHapticsStoredStrength() == CU_TOUCH_STRENGTH_STRONG);
        [defaults setInteger:7 forKey:CUTouchHapticsStrengthKey];
        CHECK(CUTouchHapticsStoredStrength() == CU_TOUCH_STRENGTH_NORMAL);
        [defaults setObject:@"Maximum" forKey:CUTouchHapticsStrengthKey];
        CHECK(CUTouchHapticsStoredStrength() == CU_TOUCH_STRENGTH_NORMAL);
        if (saved) [defaults setObject:saved forKey:CUTouchHapticsStrengthKey];
        else [defaults removeObjectForKey:CUTouchHapticsStrengthKey];
    }
    if (failures) return EXIT_FAILURE;
    printf("touch haptics: all checks passed\n");
    return EXIT_SUCCESS;
}

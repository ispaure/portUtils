# LaunchMenu

For developers of the iOS game ports. After reading this you can give a port the
launcher and settings screens every port shares: a home screen with
Play, Import Game Files, Settings, a Saves & Progression shortcut, About &
Diagnostics and the connected-input icons; settings in the same six categories in the
same order in every game; quick settings over a paused game. It adapts to iPhone,
iPad, Stage Manager windows, the iPhone Duo's cover and open displays, and is
operated by touch, pointer, keyboard or controller.

The framework is ours. Each game supplies its option set, palette, nested pages
and callbacks.

## Categories

| Category | Holds |
| --- | --- |
| Touch | Touch style (movement, steering), aim, touch haptics; then the shared Haptics section (opt-in); control positions are fixed per build (Input's touch layouts) |
| Controller | Sticks, vibration, gyro, bindings |
| Keyboard & mouse | Key bindings, mouse sensitivity |
| Display & Sound | Resolution, frame rate, picture, external display; then the shared Battery (opt-in) and Sound sections |
| Accessibility | Text size, subtitles, motion, assists |
| Saves & Progression | iCloud Saves, difficulty, unlocks, resets; ends with Erase Saved Games when the app uses CloudSaves |

Put an option in the category a player would look in first. Hide a category with
no options through `launcher:showsCategory:`; never rename or reorder them.

The launcher ends "Display & Sound" with a Sound section of its own: "Play sound
in silent mode" (`CUAudioPlaysInSilentModeKey`, see Ports.md, "Audio"), so that
page is shown even when the port has no display options. The value lives
outside the port's `CUSettingsStore`, under the same key in every port; saving a
change re-applies `CUAudioSessionApply` and posts
`CUAudioPlaysInSilentModeDidChangeNotification`. Return NO from
`launcherShowsSilentModeSetting:` only in an app that offers the choice
elsewhere. After it comes spatial audio (`CUSpatialAudio.h`, see the
[Audio](../Audio/Audio.md) module): a note on the Control Center switch when iOS
spatializes the game, or "Spatial audio" (`CUSpatialAudioKey`, also outside the
store; a change posts `CUSpatialAudioDidChangeNotification`) when the app renders
it with `CUSpatialStereo`. Translated ports add "Display & Sound", "Sound", "Play
sound in silent mode", "Spatial audio" and their footnotes to their strings table.

## Layout

The landing page centers its title and actions in the usable viewport. Short
screens and larger text can scroll when the content exceeds that viewport.
Wide areas show the title and actions side by side. Compact layouts and
accessibility text sizes stack them. The primary action sits above the grouped
settings and diagnostics links. The title uses the port's palette, font and
optional artwork.

Settings and nested pages keep a circular Back control above the scrolling
content. Actions such as Cancel keep their text label. On large displays, the
Settings and category headings align the rail and detail columns. Narrow
windows use one column with the same settings values and touch targets.

| Condition | Layout |
| --- | --- |
| Safe width ≥ 620 pt (540 pt on the open Duo in landscape) | Category rail beside the detail page ("console") |
| Narrower, or an accessibility text size | Category index, then one page per category |
| An iOS 27.1 division region (fold) with panes ≥ 200 × 128 and 240 × 128 pt | Rail in the first pane, detail in the second, at any text size |
| An iOS 27.1 occlusion region inside the safe area | Content kept clear of it |

The rail always has a selected category. Settings opened on the index select the
first category when they show the rail; when the window widens while the index is
up, the focused category is selected.

`CULaunchLayout.h` exposes the rules as plain C (`CULauncherUsesConsole`,
`CULauncherFoldPanes`, `CULauncherAvoidOcclusion`, `CUDeviceIsDuo`,
`CUDuoCoverDisplay`) for the game's own layouts; tune them with
`launcher.consoleRule`.

## Adoption

1. Compile `src/CULauncher.m` (ARC) and `src/CULaunchLayout.c` with the Input
   module's `src/CUInputDevices.m`, `src/CUMenuNavigation.m` and
   `ports/Input/src/cu_menu_nav.c`. Include `ports/Common/include`,
   `ports/Input/include`, `apple/Ports/Input/include` and
   `apple/Ports/LaunchMenu/include`. Link `UIKit`,
   `GameController` and `UniformTypeIdentifiers`.
2. Describe the options and create the launcher:

   ```objc
   CUSettingsStore *store = [[CUSettingsStore alloc] initWithKeyPrefix:@"MyGame"
       defaults:@{@"MyGameFrameRate": @60, @"MyGameSubtitles": @YES}];
   store.validator = ^BOOL(NSString *key, id value) { return MyGameOptionIsValid(key, value); };
   CULauncherStyle *style = [CULauncherStyle systemStyle];   // or the game's palettes
   CULauncher *launcher = [[CULauncher alloc] initWithStore:store style:style];
   launcher.delegate = self;
   launcher.play = ^{ … };
   launcher.dismissSettings = ^(BOOL resume) { … };
   launcher.settingsChanged = ^{ … apply live options … };
   [launcher showHome];
   ```

   A port can also subclass `CULauncher`, call `initWithStore:style:` from its own
   `init` and be its own delegate.

3. Build each category in the delegate:

   ```objc
   - (void)launcher:(CULauncher *)launcher buildCategory:(CUSettingsCategory)category builder:(CULauncherBuilder *)b {
       if (category == CUSettingsCategoryDisplay) {
           [b section:@"Performance"];
           [b choice:@"Frame rate" key:@"MyGameFrameRate" values:@[@30, @60, @120] titles:@[@"30", @"60", @"120"]];
       }
       if (category == CUSettingsCategoryProgression)
           [b button:@"iCloud Saves" icon:@"icloud" action:^(CULauncher *l, UIButton *_) {
               [CUCloudSaves.shared manageFrom:l canRestore:YES]; }];
   }
   ```

   In an app that sets up `CUCloudSaves` (found at run time; LaunchMenu does not
   link CloudSaves), Saves & Progression ends with **Erase Saved Games**, outside
   the pause settings: CloudSaves' localized confirm dialog (this device only, or
   this device and iCloud). `[b eraseSavedGames]` places it elsewhere on the page;
   `offersEraseSavedGames = NO` leaves it out.

   Rows edit `builder.draft`; each change saves the draft (only changed keys, after
   the validator) and calls `settingsChanged`. Values stored elsewhere (binding
   stores, layouts) load in `launcher:didLoadDraft:` and save in
   `launcher:saveExtraSettings:`. `launcher.showingCategoryIndex` tells the index
   from a category page.
4. Nested pages: `page:build:` adds a row that opens one. `pushPage:returnFocus:build:`
   opens a page on its first control; `pushPage:returnFocus:focus:backTitle:build:`
   opens it on a named control (scrolled into view and announced to VoiceOver) with
   another back title (for example "Cancel" on a confirmation). Back returns focusing
   `returnFocus`, or `goBackFocusing:` names the row. `pushCapturePage:…presses:` is a
   key-capture page: hardware presses go to its block first. `refreshAt:` saves and
   rebuilds the top page, `rebuildFocusing:` rebuilds without saving. For custom rows,
   `-[CULauncher label:style:]` makes a label and `palette` gives the current colors;
   `builder.addFocusable:` adds a custom control to focus order. Release page state
   (previews, sensors) in `launcherWillRebuild:`.
5. Pause: `[launcher showPauseSettings]` shows quick settings with **Resume game**;
   keys in `launchOnlyKeys` stay out of it. Set `requiresRelaunch` when an applied
   option needs a restart (Play is disabled with a note).
6. Import: set `importAvailable`, `importMessage` and `importFolder` (in
   `launcherWillShowHome:`, called before every build of the home page); the launcher
   picks the folder, shows a progress line and a Cancel button driven by the
   `NSProgress`, then the returned message.
7. About & Diagnostics: `buildDescription`, `exportDiagnostics(note)` returning a
   report URL (see the Diagnostics module), `discardDiagnostics`.
8. Call `setNavigationActive:` from scene activation. While the launcher is in
   a parent it navigates by controller (D-pad or left stick, A, B; 30 frames a
   second, nothing sampled while the scene is not foreground active) and keyboard
   (arrows, Return, keypad Enter, Escape). Each frame calls
   `launcher:navigationTick:` with the gamepad it samples (live previews), then
   dispatches that gamepad's input; `launcher:gamepadChanged:` follows a change of
   controller.

An app that caps its frame rate with `CUPowerSaving.h` returns YES from
`launcherShowsPowerSavingSetting:` (default NO), and "Display & Sound" gains a
Battery section before Sound: "Save battery in Low Power Mode"
(`CUPowerSavingKey`, on unless the player turns it off, also outside the store;
a change posts `CUPowerSavingDidChangeNotification`). While it is on and Low
Power Mode is on, or the thermal state is serious or critical,
`CUPowerSavingFrameCap(wanted)` gives at most `CUPowerSavingFrameRate` (30); the
app applies it where it sets its frame rate and again from
`CUPowerSavingObserve`'s block. iOS does not slow a game down in Low Power Mode
by itself: it only holds a ProMotion screen at 60 Hz. Translated ports add
"Battery", "Save battery in Low Power Mode" and its footnote to their strings table.

An app that calls `CUFrameCounterFrame()` for each frame it presents, and
`CUFrameCounterShow(view)` with the view over the game when play starts, returns YES
from `launcherShowsFrameCounterSetting:` (default NO), and "Display & Sound" gains a
Frame Rate section before Battery: "Show frame rate" (`CUFrameCounterKey`, off unless
the player turns it on, also outside the store; a change posts
`CUFrameCounterDidChangeNotification`, which the counter follows during play). It reads
twice a second. Compile `src/CUFrameCounter.m`; `CULauncher.m` needs only the header.
An app with a counter of its own keeps that one or moves to this, not both.
Translated ports add "Frame Rate", "Show frame rate" and its footnote to their strings table.

An app that plays its touch haptics through the Input module's `CUTouchHaptics`
returns YES from `launcherShowsHapticStrengthSetting:` (default NO), and "Touch",
then always shown, gains "Haptic strength": Normal, Strong or Maximum
(`CUTouchHapticsStrengthKey`, Normal unless the player chooses another, also outside
the store). The module applies the strength to every tap it plays, also during play;
see [Input](../Input/Input.md), "CUTouchHaptics.h". Choosing a strength saves it
through the module, which posts `CUTouchHapticsStrengthDidChangeNotification`, and
plays a sample tap at the new strength. The row is left out where
`CUTouchHapticsAvailable()` is false (iPads, Macs; a Simulator of an iPhone shows it).
LaunchMenu finds `CUTouchHaptics` at run time, so it links without it; the app compiles
`src/CUTouchHaptics.m` and links Core Haptics for the row to show. By itself the row
goes in a Haptics section at the end of "Touch", after the app's own rows, with a
footnote. To put it among the app's own rows, under its haptics switch for example,
call `[b hapticStrength]` there while building "Touch"; the launcher then adds nothing:

```objc
- (BOOL)launcherShowsHapticStrengthSetting:(CULauncher *)launcher { return YES; }

if (category == CUSettingsCategoryTouch) {
    [b section:@"Haptics"];
    [b toggle:@"Touch haptics" key:@"MyGameTouchHaptics"];
    [b hapticStrength];   // nil on an iPad
}
```

Translated ports add "Haptics", "Haptic strength", "Normal", "Strong", "Maximum" and
the footnote to their strings table.

The connected-input line shows a keyboard, a mouse and a controller icon: solid when
one is detected, struck out and dimmed when not. They scale with Dynamic Type and take
the palette's ink. VoiceOver reads `+[CUInputDevices statusStringWithStrings:]`, so
the launcher never creates the Input module's shared monitor and an app's own
GCMouse handlers stay attached.

## Styling

`CULauncherPalette` sets background, ink, surface, primary and selected fills,
outline and focus colors (separately over light and dark fills, for contrast);
`CULauncherStyle` holds the home and pause palettes, an optional title font (scaled
with Dynamic Type) and the content width limit (780 pt). A port maps its own
palette here.

From iOS 26, buttons that stand on their own (Play, the home page's actions, Back, the
category list) are Liquid Glass, and so are the home page's title and links panels,
tinted with the palette's surface. The primary button's glass is tinted with
`primaryFill` and its text keeps `primaryInk`. Rows inside a panel lie flat on it, and
settings sections keep the solid surface behind their text. Earlier systems show the
palette's plain fills everywhere.

On Mac Catalyst the launcher keeps a tablet's text sizes and button shapes, because the Mac's
own text styles are small print in a large window. A title font made from a text style shrinks
there too: give it a fixed size.

### Background art

Add `LauncherBackground.webp` (3:2) and `LauncherBackgroundPortrait.webp` (2:3) to the
app's resources and the launcher shows them behind its pages; no code is needed. A
window taller than wide shows the tall one, any other window the wide one, scaled to
fill it past the safe area and cropped around the center. The art shows at 70% over
the palette's background on the home page and at 20% on settings and other pages,
where headings stand on it. Pause settings and Reduce Transparency leave it out.
`backgroundImage` and `portraitBackgroundImage` take other files.

The art is cropped to anything from a tall phone to a nearly square foldable: keep
the edges expendable and the middle calm, and match the palette's brightness, since
the connected-input line and notices stand on it.

## Strings

All visible text goes through `-[CULauncher text:]`, which looks the English text
up in `stringsTable` of `stringsBundle`. Category titles and defaults summaries
are English keys too (`CUSettingsCategoryTitle`).

## Verification

`tests/run_tests.sh <out>` compiles the module for iOS device and Simulator with
warnings as errors, includes the headers from C and C++, and runs the layout,
power-saving and frame-counter host tests. The haptic strength's rules are tested
with the Input module (`apple/Ports/Input/tests/run_tests.sh`). Screens need a manual or UI-test check in the adopting app, for example its
own launcher UI tests.

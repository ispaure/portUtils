# portUtils

Reusable utilities beneficial to porting games on Android, iOS, iPadOS and macOS.

portUtils is source code that a port compiles into its own app, from a `vendor/portUtils`
submodule and with its own build (CMake, Xcode, Gradle or clang). It is not a standalone
app or a prebuilt library.

| Layer | Folder | Guide |
| --- | --- | --- |
| Platform-neutral C core: touch layouts, menu navigation, input math, gyro, diagnostics journal, display fit | `ports/` | [Port modules](ports/Ports.md) |
| Apple frontends: iCloud saves, launcher and settings, input, audio, external display, diagnostics, retail import, app template | `apple/Ports/` | [Apple](apple/Ports/Ports.md) |
| Android frontends: launcher and settings, input, retail import, diagnostics, external display | `android/Ports/` | [Android](android/Ports/Ports.md) |

## Requirements

### Build tools

The port that compiles portUtils supplies the toolchain. The modules target:

- Apple: Xcode with the iOS SDK (version not pinned), iOS 16 or later, arm64 ([Apple](apple/Ports/Ports.md)).
- Android: API 29 or later, compileSdk 36, Android Gradle plugin 9.3, JDK 17 ([Android](android/Ports/Ports.md)).
- C core: C11 and C++17 compiler, CMake ≥ 3.17 for [`cu_ports.cmake`](android/Ports/jni/cu_ports.cmake), the NDK on Android.
- App template scripts: Python 3.9 or later, standard library only.

Start with [Port modules](ports/Ports.md). To add the submodule to a port:

```sh
git submodule add https://github.com/ispaure/portUtils.git vendor/portUtils
```

Contributors: read [AGENTS.md](AGENTS.md). License: [MIT](LICENSE.md).

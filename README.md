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

portUtils has no build of its own and no dependency of its own. The port that compiles it
supplies the toolchain; these are the levels the modules are written and tested for.

### Build tools

| For | Needs |
| --- | --- |
| Apple frontends | Xcode with the iOS SDK and `xcrun clang` (Objective-C with ARC, C11, C++17). Deployment target iOS 16 or later, arm64 device and Simulator; Mac apps made from the iPhone app at `arm64-apple-ios17.0-macabi`. iOS 27 and 27.1 features compile only with that SDK and fall back otherwise. No Xcode version is pinned. See [Apple](apple/Ports/Ports.md). |
| Android frontends | Android 10 (API 29) and later, arm64; compileSdk 36, Android Gradle plugin 9.3 (the tests use 9.3.1 and Gradle 9.5.0), JDK 17, `androidx.core` 1.13.0. See [Android](android/Ports/Ports.md). |
| C core | A C11 and C++17 compiler, CMake through [`ports/ports.cmake`](ports/ports.cmake); for Android, the NDK through [`cu_ports.cmake`](android/Ports/jni/cu_ports.cmake). Neither file sets `cmake_minimum_required`: the port does. `cu_ports.cmake` uses `CMAKE_CURRENT_FUNCTION_LIST_DIR`, which needs CMake 3.17 or later. |
| App template scripts | Python 3.9 or later, standard library only; `sips` for icons. See [AppTemplate](apple/Ports/AppTemplate/AppTemplate.md). |

The test commands for each layer, and the tools they need, are in [AGENTS.md](AGENTS.md).

Start with [Port modules](ports/Ports.md). To add the submodule to a port:

```sh
git submodule add https://github.com/ispaure/portUtils.git vendor/portUtils
```

Contributors: read [AGENTS.md](AGENTS.md). License: [MIT](LICENSE.md).

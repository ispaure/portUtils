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

Start with [Port modules](ports/Ports.md). To add the submodule to a port:

```sh
git submodule add https://github.com/ispaure/portUtils.git vendor/portUtils
```

Contributors: read [AGENTS.md](AGENTS.md). License: [MIT](LICENSE.md).

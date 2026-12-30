# portUtils contributor guidance

Read [Port modules](ports/Ports.md) and the guide of the module you change before changing
a shared interface.

- Shared rules that do not depend on a platform go in the C core (`ports/`); the frontends
  in `apple/Ports` and `android/Ports` sample devices and draw. The three folders depend on
  each other by relative path and on nothing else: keep them together, and don't import
  another shared library.
- Game-specific rules (option sets, save layouts, file manifests, action names, build
  policy) stay in the port that compiles the modules.
- Preserve public names (headers, `CU…` and `cu_…` symbols, CMake functions, the Gradle
  module and Kotlin package) and everything that identifies stored data: CloudKit
  containers, record names and types, defaults keys, archive and journal formats, file
  provider authorities. Some keep the spelling `commonutils`, from the library these
  modules came from. Do not infer stability from names.
- Update the module's guide with every contract change. Each module folder has a
  same-named guide linked by its parent; README files stay short links to it.
- Run the tests of what you changed, and of the frontends that use it, with an empty
  scratch folder. Report checks you could not run.

  | Changed | Run |
  | --- | --- |
  | C core | `ports/tests/run_tests.sh <output dir>` |
  | An Apple module | `apple/Ports/<Module>/tests/run_tests.sh <output dir>` (Input also has `check_compile.sh`) |
  | App template | `python3 -m unittest discover -s tests`, from `apple/Ports/AppTemplate` |
  | Android frontends | `android/Ports/tests/run_tests.sh <output dir>` |

## Keep the library generic

portUtils is vendored by many game ports and apps, and it names none of them: no game
title, abbreviation of one, character, studio, engine nickname or repository name.

- Code, comments, tests, fixtures, docs, commit messages and branch names describe
  behaviour, not who uses it: write "default" or "for games that list saves by file
  date", not a project's name. Use neutral fixture names (`Sample`, `example`, `puzzle`).
- Adoption notes, migration steps tied to one project, and consumer-specific checks
  belong in that consumer's repository.
- Before you commit, read the diff and the message for the names of the projects that
  vendor portUtils, including the one you are working from.
- Don't rewrite published history: every consumer's pin points at it.

## Working copies

Change portUtils through the `vendor/portUtils` submodule of a project that uses it:
commit there on `main`, push, then move the project's pin. Fetch first; other projects do
the same. Work on `main` by default, and create a separate branch only for a concrete
reason, such as isolating concurrent work or a risky experiment.

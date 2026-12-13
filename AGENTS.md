# AGENTS.md

Guidance for AI coding agents working in this repository.

## Project

`flutter_future_progress_dialog` — a published pub.dev package (Nerdy Pro) that shows a modal progress dialog while a `Future` runs and returns the result as a sealed `ProgressDialogResult<T>`. Pure Dart/Flutter library, no platform channels or native code.

## Commands

```shell
flutter pub get                                  # run in both root and example/ — analyze covers example/ and errors out without its deps
dart analyze --fatal-infos                       # CI gate — infos fail the build, not just warnings
flutter test                                     # full suite on the VM
flutter test --platform chrome                   # full suite on the web
flutter test test/progress_dialog_test.dart      # single file
flutter test --plain-name 'completes with some error'   # single test by name
flutter pub publish --dry-run                    # CI gate — checks package metadata/pubignore
cd example && flutter run                        # demo app (Material / Cupertino / custom / cancellable / failure)
```

Do not run `dart format .` — the codebase is formatted at ~120 columns while `dart format` defaults to 80, so it rewrites nearly every file. No format check runs in CI.

## Architecture

Everything lives in `lib/src/`; `lib/flutter_future_progress_dialog.dart` is the barrel and exports **only** `src/result.dart` and `src/show_progress_dialog.dart`. `ProgressBarDialog` and `CupertinoProgressBarDialog` are intentionally not part of the public API — a new file in `lib/src/` is invisible to consumers until added to the barrel.

### Dialog lifecycle (the non-obvious part)

`lib/src/show_progress_dialog.dart` does not call `showDialog`. It constructs the route itself so the route object can be captured in a `late final` and referenced from the builder:

1. `NavigatorState` is resolved **before** any `await` and passed into `_callback` — the dialog's `BuildContext` may be unmounted by the time the task finishes (fixed in 1.5.0, regression-tested).
2. A `DialogRoute` / `CupertinoDialogRoute` is pushed manually with `barrierDismissible: false`; Material also carries `InheritedTheme.capture(...)` so themes survive crossing into the root navigator.
3. The route's child is wrapped in `ExactlyOnce` (`lib/src/exactly_once.dart`), which fires the task from a post-frame callback guarded by a `Completer` — `build` runs many times during the dialog animation, so this guarantees the future starts exactly once.
4. `_Outcome<T>` accepts the first result from task completion, route pop, or subtree disposal. A pop without a result or disposal yields `Cancelled<T>`. Keep the post-frame check in `track` for navigators disposed before the dialog's first build, when `ExactlyOnce.onDispose` cannot fire.
5. `_callback` settles the task result **before** removing the route so disposal cannot overwrite it. If `route.isActive`, it calls `navigator.removeRoute(route, result)` to preserve any newer route pushed on top.

The private `Task<T>.result()` extension converts task values to `Success` and catches synchronous and asynchronous task errors as `Failure` with the original stack trace.

`showAdaptiveProgressDialog` reads `Theme.of(context).platform` to honor theme overrides and support Flutter Web. It selects Cupertino on iOS and macOS and Material elsewhere. Forward shared options such as `barrierColor` to both branches.

Version 3 requires Flutter 3.47.0 and Dart 3.13.0 or later. Use `package:material_ui/material_ui.dart` and `package:cupertino_ui/cupertino_ui.dart` in the library, tests, and example. Keep `package:flutter/widgets.dart` for shared framework APIs. The 2.x line uses the SDK's legacy UI libraries, whose theme and localization types are distinct from the standalone versions.

### Result type

`lib/src/result.dart` defines the sealed `ProgressDialogResult<T>` with three value-equal variants, `Success<T>`, `Failure<T>`, and `Cancelled<T>`. Adding a variant breaks exhaustive switches. A nullable task returning null produces `Success<T>(null)`. Dismissing the dialog leaves any running task in progress and discards its eventual outcome.

### Testing

Widget tests drive the dialog through a `SchedulerBinding.addPostFrameCallback` + `Completer` pattern rather than tapping. `pumpAndSettle` hangs while a task is in flight (the dialog animates indefinitely), so tests that must observe the mid-flight state pump exactly two frames manually — one to build, one to fire `ExactlyOnce`.

## Release

Keep the version in `pubspec.yaml`, `CHANGELOG.md`, and the local package entry in `example/pubspec.lock` in sync. Run `flutter pub publish --dry-run` to check the archive. It includes the example source and excludes generated platform scaffolding, agent instructions, images, build output, and IDE files.

Pushing a `vMAJOR.MINOR.PATCH` tag triggers `.github/workflows/publish.yaml`. The workflow verifies the tag against `pubspec.yaml`, runs analysis and VM and Chrome tests, then publishes via OIDC after approval in the `pub_publish` GitHub environment.

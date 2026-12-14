# flutter_future_progress_dialog

Show a Material, Cupertino, or platform-adaptive progress dialog while a `Future` runs.

[![Pub Version](https://img.shields.io/pub/v/flutter_future_progress_dialog)](https://pub.dev/packages/flutter_future_progress_dialog)
[![Pub Points](https://img.shields.io/pub/points/flutter_future_progress_dialog)](https://pub.dev/packages/flutter_future_progress_dialog/score)
![GitHub License](https://img.shields.io/github/license/nerdy-pro/flutter-progress-dialog)

![Animated demo of a Flutter progress dialog showing a loading spinner while an async task runs on iPhone](https://raw.githubusercontent.com/nerdy-pro/flutter-progress-dialog/main/img/flutter_progress_dialog.gif)

A single `await` returns a `ProgressDialogResult<T>`. Use `Success` to read the value, `Failure` to inspect the error, or `Cancelled` to handle early dismissal.

[Nerdy Pro](https://nerdy.pro) develops and maintains [Flutter Future Progress Dialog](https://nerdy.pro/open-source/flutter-progress-dialog).

## Contents

- [Quick start](#quick-start)
- [Why use flutter_future_progress_dialog](#why-use-flutter_future_progress_dialog)
- [Features](#features)
- [Requirements and platform support](#requirements-and-platform-support)
- [Installation](#installation)
- [Usage](#usage)
- [API reference](#api-reference)
- [FAQ](#faq)
- [Migrating from 2.x](#migrating-from-2x)
- [Migrating from 1.x](#migrating-from-1x)
- [Known limitations](#known-limitations)
- [Contributing](#contributing)
- [License](#license)

## Quick start

Version 3 uses Flutter's standalone UI packages. If your app still uses the SDK's Material or Cupertino imports, [check the migration guide](#migrating-from-2x) before upgrading.

After [installation](#installation), call `showProgressDialog` from a widget below the `MaterialApp` provided by `material_ui`.

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_future_progress_dialog/flutter_future_progress_dialog.dart';

Future<String> fetchData() async {
  await Future.delayed(const Duration(seconds: 2));
  return 'Hello';
}

Future<void> onButtonPressed(BuildContext context) async {
  final result = await showProgressDialog(
    context: context,
    future: fetchData,
  );

  switch (result) {
    case Success(:final value):
      print('Got: $value');
    case Failure(:final error):
      print('Error: $error');
    case Cancelled():
      print('Dismissed before the task finished');
  }
}
```

Pass `fetchData` without parentheses so the task starts once the dialog appears.

## Why use flutter_future_progress_dialog

With `showDialog`, you have to close the route on both success and failure. If you use the widget's `BuildContext` after `await`, you also need to check `context.mounted`.

```dart
// Without the package
Future<void> onButtonPressed(BuildContext context) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    final value = await fetchData();
    if (context.mounted) Navigator.of(context).pop();
    print('Got: $value');
  } catch (error) {
    if (context.mounted) Navigator.of(context).pop();
    print('Error: $error');
  }
}
```

```dart
// With flutter_future_progress_dialog
Future<void> onButtonPressed(BuildContext context) async {
  final result = await showProgressDialog(context: context, future: fetchData);
  // result is Success, Failure, or Cancelled — the dialog is already closed
}
```

`showProgressDialog` closes its own route, even if another route opens while the task runs. If the task throws, you get a `Failure` with the original stack trace.

Use a modal dialog when you need to block interaction during a task such as signing in or saving a file.

For inline loading indicators, percentage bars, or tasks that need a stop button, see [Known limitations](#known-limitations).

## Features

- Choose Material or Cupertino, or let the app's theme select the style.
- Supply a custom widget with `builder`.
- Handle values, errors with stack traces, and early dismissal in a single `switch`.
- Run tasks that return `void` or a nullable value. A successful `null` result is `Success(null)`.

## Requirements and platform support

| | |
|---|---|
| **Flutter SDK** | `>=3.47.0` |
| **Dart SDK** | `^3.13.0` |
| **UI packages** | [material_ui](https://pub.dev/packages/material_ui) and [cupertino_ui](https://pub.dev/packages/cupertino_ui) |
| **License** | MIT |

[pub.dev](https://pub.dev/packages/flutter_future_progress_dialog) lists support for Android, iOS, macOS, Windows, Linux, and Web.

## Installation

```shell
flutter pub add flutter_future_progress_dialog
```

Or add it to `pubspec.yaml` manually:

```yaml
dependencies:
  flutter_future_progress_dialog: ^3.0.0
```

Then import it:

```dart
import 'package:flutter_future_progress_dialog/flutter_future_progress_dialog.dart';
```

## Usage

### Material dialog

`showProgressDialog` shows a `CircularProgressIndicator` in a Material dialog. It closes the dialog when the task finishes.

```dart
final result = await showProgressDialog(
  context: context,
  future: () => fetchData(),
);
```

The `future` parameter takes a callback that returns a `Future`. You can also pass `future: fetchData` directly.

### Cupertino and adaptive dialogs

`showCupertinoProgressDialog` always shows a `CupertinoActivityIndicator`. `showAdaptiveProgressDialog` uses Cupertino on iOS and macOS and Material elsewhere.

Like Flutter's `showAdaptiveDialog`, the adaptive dialog reads `Theme.of(context).platform`. It respects `ThemeData.platform` overrides, including on the web.

```dart
// Always iOS style
final result = await showCupertinoProgressDialog(
  context: context,
  future: () => fetchData(),
);

// Cupertino on iOS/macOS, Material elsewhere
final result = await showAdaptiveProgressDialog(
  context: context,
  future: () => fetchData(),
);
```

### Custom dialogs

Pass a `builder` to replace the default dialog. The dialog still closes automatically when the task finishes.

```dart
final result = await showProgressDialog(
  context: context,
  future: () => fetchData(),
  builder: (context) => const AlertDialog(
    content: Text('Loading, please wait...'),
  ),
);
```

If `builder` throws, the dialog closes and returns a `Failure` with the original error and stack trace. A failure on the first build skips the task. If a later rebuild fails, the task keeps running and the package discards its result.

### Handling results

Dart checks that a `switch` on the sealed `ProgressDialogResult<T>` covers all three variants.

| Variant | Meaning | Carries |
|---|---|---|
| `Success<T>` | The task completed | `value` |
| `Failure<T>` | The task or the dialog builder threw | `error`, `stackTrace` |
| `Cancelled<T>` | The dialog was dismissed before the task delivered a result | nothing |

```dart
switch (result) {
  case Success(:final value):
    // Use the value
    break;
  case Failure(:final error, :final stackTrace):
    // Handle the error
    break;
  case Cancelled():
    // The user dismissed the dialog
    break;
}
```

You can also inspect or transform a result without a `switch`.

```dart
result.isSuccess;   // true if Success
result.isError;     // true if Failure
result.isCancelled; // true if Cancelled
result.unwrap();    // returns the value, throws the error, or throws
                    // ProgressDialogCancelledException if cancelled
result.map((v) => v.toString());     // transforms a Success value, passes the rest through
result.flatMap((v) => otherResult);  // chains results
```

### Dismissing the dialog

Tapping outside the dialog has no effect. Users can dismiss it with the Android back button or a custom button that calls `Navigator.pop`. Both return `Cancelled<T>`.

```dart
final result = await showProgressDialog(
  context: context,
  future: () => slowUpload(),
  builder: (dialogContext) => Dialog(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
      ],
    ),
  ),
);
```

If the dialog closes before the task starts, the package skips the task. If the task is already running, it continues and the package discards its eventual value or error. To stop the work, use a cancellation mechanism such as your HTTP client's `CancelToken`.

## API reference

### Functions

| Function | Dialog style | Returns |
|---|---|---|
| `showProgressDialog<T>` | Material `Dialog` with a `CircularProgressIndicator` | `Future<ProgressDialogResult<T>>` |
| `showCupertinoProgressDialog<T>` | `CupertinoPopupSurface` with a `CupertinoActivityIndicator` | `Future<ProgressDialogResult<T>>` |
| `showAdaptiveProgressDialog<T>` | Cupertino on iOS and macOS, Material elsewhere, per `Theme.of(context).platform` | `Future<ProgressDialogResult<T>>` |

### Parameters

| Parameter | Type | Default | Available on |
|---|---|---|---|
| `context` | `BuildContext` | required | all |
| `future` | `Future<T> Function()` | required | all |
| `builder` | `WidgetBuilder?` | `null` | all |
| `useRootNavigator` | `bool` | `true` | all |
| `anchorPoint` | `Offset?` | `null` | all |
| `barrierLabel` | `String?` | `null` | all |
| `barrierColor` | `Color?` | Material: dialog theme, then `Colors.black54`. Cupertino: the Cupertino default | all |
| `requestFocus` | `bool?` | `null` | all |
| `useSafeArea` | `bool` | `true` | Material, adaptive (Material only) |
| `traversalEdgeBehavior` | `TraversalEdgeBehavior?` | `closedLoop` | Material, adaptive (Material only) |
| `fullscreenDialog` | `bool` | `false` | Material |
| `animationStyle` | `AnimationStyle?` | `null` | Material |

### Types

| Type | Description |
|---|---|
| `ProgressDialogResult<T>` | Sealed type with `Success<T>`, `Failure<T>`, and `Cancelled<T>` variants |
| `Task<T>` | Typedef for `Future<T> Function()`, the shape of the `future` parameter |
| `ProgressDialogCancelledException` | Thrown by `unwrap()` when the result is `Cancelled` |

The [example app](https://github.com/nerdy-pro/flutter-progress-dialog/tree/main/example) shows Material and Cupertino dialogs, custom widgets, dismissal, and error handling.

## FAQ

### Does dismissing the dialog cancel the Future?

No. [Dismissing the dialog](#dismissing-the-dialog) returns `Cancelled<T>`. Any work that has already started continues.

### Can the user dismiss the progress dialog by tapping outside it?

No. All three functions set `barrierDismissible: false`. The Android back button still works.

### How do I handle errors thrown by the task?

Handle `Failure<T>` in the [result switch](#handling-results). It contains the original `error` and `stackTrace`, so you don't need a `try`/`catch` for task errors.

### Does it work with `Future<void>` or a nullable type?

Yes. A successful `Future<void>` yields `Success<void>`. A task that returns `null` yields `Success<T>(null)`. Only early dismissal yields `Cancelled<T>`.

### Does it work on Flutter Web?

Yes. The [adaptive dialog](#cupertino-and-adaptive-dialogs) reads the platform from the theme without using `dart:io`.

### What is the difference between the three functions?

Only the adaptive function chooses a style at runtime. All three accept the same task callback and return the same result type. See the [function comparison](#functions).

### Do I need to check `context.mounted` after awaiting?

Yes, if you use `context` again. Your widget may have unmounted while the task was running.

## Migrating from 2.x

Version 3 keeps the dialog functions and result types from 2.x. The breaking change is how the dialogs find your app's theme and localizations. The standalone UI packages define their own Dart types, so a dialog in an app using the legacy SDK imports can fall back to a default theme or fail with `No MaterialLocalizations found`.

**If your app still uses the SDK's UI libraries**, keep `flutter_future_progress_dialog: ^2.0.0` until you migrate. Flutter documents [using migrated dependencies in an unmigrated app](https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui#using-migrated-dependencies-in-an-unmigrated-app), including the limits of temporary workarounds.

### Upgrading to 3.x

1. Use Flutter 3.47.0 or later with Dart 3.13.0 or later.
2. Follow [Flutter's UI migration guide](https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui). Add the UI packages your app imports directly and update the imports in your app root, custom dialog builders, and tests.

   | Legacy import | Standalone import |
   |---|---|
   | `package:flutter/material.dart` | `package:material_ui/material_ui.dart` |
   | `package:flutter/cupertino.dart` | `package:cupertino_ui/cupertino_ui.dart` |

3. Set `flutter_future_progress_dialog: ^3.0.0` in `pubspec.yaml` and run `flutter pub get`.
4. Open the dialogs your app uses and check their colors, localizations, and any `ThemeData.platform` overrides. Existing task callbacks and result switches need no changes.

## Migrating from 1.x

Version 2.0.0 introduced two breaking changes. If you are upgrading directly to 3.x, also follow [Migrating from 2.x](#migrating-from-2x).

### `ProgressDialogResult` has a third variant

Version 2 added `Cancelled<T>` for early dismissal. Previously, dismissing the dialog could cause a crash. If your `switch` only covers `Success` and `Failure`, Dart now reports an error like this:

```
The type 'ProgressDialogResult<String>' isn't exhaustively matched by the switch
cases since it doesn't match the pattern 'Cancelled<String>()'.
```

Add the missing arm:

```dart
switch (result) {
  case Success(:final value):
    // ...
  case Failure(:final error):
    // ...
  case Cancelled():          // <-- add this
    // The dialog was dismissed before the task delivered a result
}
```

To ignore cancellation, return early.

```dart
if (result.isCancelled) return;
```

Existing calls to `isSuccess`, `isError`, `unwrap()`, `map()`, and `flatMap()` still compile. `unwrap()` now throws `ProgressDialogCancelledException` for `Cancelled`. A successful `null` value still yields `Success(null)`.

### `showAdaptiveProgressDialog` follows the app theme

`showAdaptiveProgressDialog` now reads `Theme.of(context).platform`, just like Flutter's `showAdaptiveDialog`. Apps that override `ThemeData.platform` now get the corresponding dialog style. The old host OS check used `dart:io` and threw on Flutter Web.

To use a fixed style, call `showProgressDialog` or `showCupertinoProgressDialog` directly.

## Known limitations

- The package shows a modal dialog. For inline loading, put a progress indicator in your page's widget tree.
- The default spinner shows no percentage or step count. The package has no API for reporting progress.
- [Dismissing the dialog](#dismissing-the-dialog) leaves any running task in progress. Your app must handle stopping the work.

## Contributing

Issues and pull requests are welcome at [github.com/nerdy-pro/flutter-progress-dialog](https://github.com/nerdy-pro/flutter-progress-dialog).

## License

MIT License. Copyright © 2023–2026 [Nerdy Pro Limited](https://nerdy.pro). See [LICENSE](LICENSE) for details.

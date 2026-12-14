import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_future_progress_dialog/flutter_future_progress_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('showProgressDialog completes with some value',
      (WidgetTester tester) async {
    final completer = Completer<ProgressDialogResult<String>?>();
    dialogTest(BuildContext context) async {
      final result = await showProgressDialog(
        context: context,
        future: () async {
          await Future.delayed(
            const Duration(seconds: 1),
          );
          return 'ok';
        },
      );
      completer.complete(result);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Builder(
            builder: (context) {
              SchedulerBinding.instance.addPostFrameCallback((timeStamp) {
                dialogTest(context).ignore();
              });
              return Container();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final result = await completer.future;
    expect(result.runtimeType, Success<String>);
    expect((result as Success<String>).value, 'ok');
  });

  testWidgets('Material dialog captures a local theme and uses the app locale on the root navigator',
      (WidgetTester tester) async {
    const color = Color(0xff285894);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fr')],
        home: Theme(
          data: ThemeData(primaryColor: color),
          child: const Scaffold(),
        ),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    final label = MaterialLocalizations.of(context).modalBarrierDismissLabel;
    final task = Completer<void>();
    final result = showProgressDialog(context: context, future: () => task.future);
    await tester.pump();
    await tester.pump();

    final dialog = tester.element(find.byType(CircularProgressIndicator));
    expect(Theme.of(dialog).primaryColor, color);
    expect(ModalRoute.of(dialog)!.barrierLabel, label);
    task.complete();
    await tester.pumpAndSettle();
    expect(await result, isA<Success<void>>());
  });

  testWidgets('Cupertino dialog uses the host theme and localized barrier label',
      (WidgetTester tester) async {
    const color = Color(0xff285894);
    await tester.pumpWidget(
      const CupertinoApp(
        localizationsDelegates: GlobalCupertinoLocalizations.delegates,
        supportedLocales: [Locale('fr')],
        theme: CupertinoThemeData(primaryColor: color),
        home: CupertinoPageScaffold(child: SizedBox()),
      ),
    );
    final context = tester.element(find.byType(CupertinoPageScaffold));
    final label = CupertinoLocalizations.of(context).modalBarrierDismissLabel;
    final task = Completer<void>();
    final result = showCupertinoProgressDialog(context: context, future: () => task.future);
    await tester.pump();
    await tester.pump();

    final dialog = tester.element(find.byType(CupertinoActivityIndicator));
    expect(CupertinoTheme.of(dialog).primaryColor, color);
    expect(ModalRoute.of(dialog)!.barrierLabel, label);
    task.complete();
    await tester.pumpAndSettle();
    expect(await result, isA<Success<void>>());
  });

  testWidgets('disposing the navigator before the first dialog build cancels without starting the task',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    var calls = 0;
    ProgressDialogResult<int>? outcome;
    showProgressDialog<int>(
      context: tester.element(find.byType(Scaffold)),
      future: () async => ++calls,
    ).then((result) => outcome = result);

    // Replace the navigator before the dialog has a subtree to dispose.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(outcome, isA<Cancelled<int>>());
    expect(calls, 0);
  });

  for (final (style, show, platform) in [
    ('Material', showProgressDialog<int>, null),
    ('Cupertino', showCupertinoProgressDialog<int>, null),
    ('adaptive iOS', showAdaptiveProgressDialog<int>, TargetPlatform.iOS),
    ('adaptive Android', showAdaptiveProgressDialog<int>, TargetPlatform.android),
  ]) {
    Future<BuildContext> pumpHost(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: ThemeData(platform: platform), home: const Scaffold()),
      );
      return tester.element(find.byType(Scaffold));
    }

    testWidgets('popping the $style dialog in its first frame cancels without starting the task',
        (WidgetTester tester) async {
      final context = await pumpHost(tester);
      final navigator = Navigator.of(context);
      var calls = 0;

      // Queue the pop before the dialog registers its own post-frame callback.
      SchedulerBinding.instance.addPostFrameCallback((_) => navigator.pop());
      final result = show(context: context, future: () async => ++calls);
      await tester.pumpAndSettle();

      expect(await result, isA<Cancelled<int>>());
      expect(calls, 0);
    });

    testWidgets('a throwing $style dialog builder fails without starting the task',
        (WidgetTester tester) async {
      final context = await pumpHost(tester);
      final navigator = Navigator.of(context);
      final error = StateError('builder failed');
      final trace = StackTrace.current;
      var calls = 0;
      ProgressDialogResult<int>? outcome;

      show(
        context: context,
        future: () async => ++calls,
        builder: (_) => Error.throwWithStackTrace(error, trace),
      ).then((result) => outcome = result);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(outcome, isA<Failure<int>>());
      final failure = outcome as Failure<int>;
      expect(failure.error, same(error));
      expect(failure.stackTrace.toString(), trace.toString());
      expect(calls, 0);
      expect(navigator.canPop(), isFalse);
    });

    for (final (completion, fails) in [('value', false), ('error', true)]) {
      testWidgets('a failed $style rebuild preserves the newer route and ignores a late $completion',
          (WidgetTester tester) async {
        final context = await pumpHost(tester);
        final navigator = Navigator.of(context);
        final error = StateError('rebuild failed');
        final task = Completer<int>();
        var calls = 0;
        ProgressDialogResult<int>? outcome;

        show(
          context: context,
          future: () {
            calls++;
            return task.future;
          },
          builder: (context) {
            if (!ModalRoute.of(context)!.isCurrent) throw error;
            return const Text('Loading');
          },
        ).then((result) => outcome = result);
        await tester.pump();
        await tester.pump();
        expect(calls, 1);

        navigator.push<void>(MaterialPageRoute(builder: (_) => const Text('New page')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(outcome, isA<Failure<int>>());
        expect((outcome as Failure<int>).error, same(error));
        expect(find.text('New page'), findsOneWidget);
        navigator.pop();
        await tester.pumpAndSettle();
        expect(navigator.canPop(), isFalse);

        if (fails) {
          task.completeError(StateError('task failed after the dialog closed'));
        } else {
          task.complete(42);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect((outcome as Failure<int>).error, same(error));
        expect(calls, 1);
      });
    }
  }

  testWidgets('a newer route stays open and rebuilding the dialog never restarts its task',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));
    final navigator = Navigator.of(context);
    final task = Completer<String>();
    var calls = 0;
    var builds = 0;
    final result = showProgressDialog<String>(
      context: context,
      future: () {
        calls++;
        return task.future;
      },
      builder: (context) {
        builds++;
        // Subscribe to route changes so pushing another page triggers a rebuild.
        return Text(ModalRoute.of(context)!.isCurrent ? 'Loading' : 'Covered');
      },
    );
    await tester.pump();
    await tester.pump();
    expect(calls, 1);
    final initialBuilds = builds;

    navigator.push<void>(MaterialPageRoute(builder: (_) => const Text('New page')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(builds, greaterThan(initialBuilds));
    task.complete('ok');
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(await result, const Success<String>('ok'));
    expect(find.text('New page'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isFalse);
  });

  // Regression test: when the dialog is on a nested navigator and that navigator
  // is removed from the tree while the task is in-flight, the navigator force-
  // disposes its routes without completing `Route.popped`. A result derived from
  // `Navigator.push` alone would therefore never arrive and the caller would
  // await forever. The dialog's own dispose signal settles it as Cancelled.
  //
  // Note this asserts on a captured value rather than awaiting the call: a
  // regression here hangs rather than throws, so awaiting would stall the suite
  // instead of failing it.
  testWidgets(
    'showProgressDialog returns Cancelled when its navigator is disposed mid-task',
    (WidgetTester tester) async {
      final taskCompleter = Completer<void>();
      final showNestedNav = ValueNotifier(true);
      late BuildContext nestedContext;
      ProgressDialogResult<String>? outcome;

      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: showNestedNav,
            builder: (_, show, _) {
              if (!show) return const SizedBox();
              return Navigator(
                onGenerateRoute: (_) => MaterialPageRoute(
                  builder: (ctx) {
                    nestedContext = ctx;
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Launch the dialog on the nested navigator.
      showProgressDialog<String>(
        context: nestedContext,
        future: () async {
          await taskCompleter.future;
          return 'ok';
        },
        useRootNavigator: false,
      ).then((result) => outcome = result);

      // Let the dialog build and ExactlyOnce fire _callback.
      // Can't use pumpAndSettle here — the pending task keeps the dialog
      // animating indefinitely, so we pump two frames manually: one to
      // build the widget tree and one to fire the post-frame callback.
      await tester.pump();
      await tester.pump();

      // Remove the nested navigator from the tree — this disposes all its
      // routes and unmounts the dialog's subtree while the task is running.
      showNestedNav.value = false;
      await tester.pumpAndSettle();

      expect(
        outcome,
        isA<Cancelled<String>>(),
        reason: 'the caller must be released when the navigator goes away',
      );

      // The task is not interrupted; completing it later changes nothing.
      taskCompleter.complete();
      await tester.pumpAndSettle();
      expect(outcome, isA<Cancelled<String>>());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'showCupertinoProgressDialog returns Cancelled when its navigator is disposed mid-task',
    (WidgetTester tester) async {
      final taskCompleter = Completer<void>();
      final showNestedNav = ValueNotifier(true);
      late BuildContext nestedContext;
      ProgressDialogResult<String>? outcome;

      await tester.pumpWidget(
        CupertinoApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: showNestedNav,
            builder: (_, show, _) {
              if (!show) return const SizedBox();
              return Navigator(
                onGenerateRoute: (_) => CupertinoPageRoute(
                  builder: (ctx) {
                    nestedContext = ctx;
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      showCupertinoProgressDialog<String>(
        context: nestedContext,
        future: () async {
          await taskCompleter.future;
          return 'ok';
        },
        useRootNavigator: false,
      ).then((result) => outcome = result);

      await tester.pump();
      await tester.pump();

      showNestedNav.value = false;
      await tester.pumpAndSettle();

      expect(outcome, isA<Cancelled<String>>());

      taskCompleter.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('showProgressDialog completes with some error',
      (WidgetTester tester) async {
    final completer = Completer<ProgressDialogResult<String>?>();
    dialogTest(BuildContext context) async {
      final result = await showProgressDialog(
        context: context,
        future: () async {
          await Future.delayed(
            const Duration(seconds: 1),
          );
          final error = await Future<String>.error('error');
          return error;
        },
      );
      completer.complete(result);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Builder(
            builder: (context) {
              SchedulerBinding.instance.addPostFrameCallback((timeStamp) {
                dialogTest(context).ignore();
              });
              return Container();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final result = await completer.future;
    expect(result.runtimeType, Failure<String>);
    expect((result as Failure<String>).error, 'error');
  });

  // Regression test: the dialog is modal but not un-poppable. The Android
  // system back button pops the DialogRoute, push() resolves with null, and
  // the old `result!` threw "Null check operator used on a null value".
  testWidgets(
    'showProgressDialog returns Cancelled when the back button dismisses the dialog',
    (WidgetTester tester) async {
      final taskCompleter = Completer<String>();
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String>(
                    context: context,
                    future: () => taskCompleter.future,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(await completer.future, isA<Cancelled<String>>());
      expect(tester.takeException(), isNull);

      // The task is not interrupted — it finishes and its value is discarded.
      taskCompleter.complete('ok');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  // A custom `builder` can render its own cancel affordance, which pops the
  // route out from under the in-flight task.
  testWidgets(
    'showProgressDialog returns Cancelled when a custom builder pops the route',
    (WidgetTester tester) async {
      final taskCompleter = Completer<String>();
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String>(
                    context: context,
                    future: () => taskCompleter.future,
                    builder: (dialogContext) => Dialog(
                      child: TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(await completer.future, isA<Cancelled<String>>());
      expect(tester.takeException(), isNull);

      taskCompleter.complete('ok');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'showCupertinoProgressDialog returns Cancelled when the back button dismisses the dialog',
    (WidgetTester tester) async {
      final taskCompleter = Completer<String>();
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              SchedulerBinding.instance.addPostFrameCallback((_) {
                showCupertinoProgressDialog<String>(
                  context: context,
                  future: () => taskCompleter.future,
                ).then(completer.complete);
              });
              return Container();
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(await completer.future, isA<Cancelled<String>>());
      expect(tester.takeException(), isNull);

      taskCompleter.complete('ok');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  // The narrow window where the route is mid-dismiss but not yet gone: the
  // callback must not try to remove a route the navigator is already popping.
  testWidgets(
    'showProgressDialog returns Cancelled when the task completes during the dismiss animation',
    (WidgetTester tester) async {
      final taskCompleter = Completer<String>();
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String>(
                    context: context,
                    future: () => taskCompleter.future,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Let the navigator process the pop, then resolve the task while the
      // dismiss animation is still running.
      await tester.binding.handlePopRoute();
      await tester.pump();
      taskCompleter.complete('ok');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(await completer.future, isA<Cancelled<String>>());
      expect(tester.takeException(), isNull);
    },
  );

  // The opposite side of that race: a back press that has been requested but
  // not yet delivered does not invalidate a task that finishes first. The
  // dialog closes with the value it actually produced.
  testWidgets(
    'showProgressDialog returns Success when the task wins the race against a pending pop',
    (WidgetTester tester) async {
      final taskCompleter = Completer<String>();
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String>(
                    context: context,
                    future: () => taskCompleter.future,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      tester.binding.handlePopRoute().ignore();
      taskCompleter.complete('ok');
      await tester.pumpAndSettle();

      expect(await completer.future, const Success<String>('ok'));
      expect(tester.takeException(), isNull);
    },
  );

  test('Failure.unwrap preserves the original error and stack trace', () {
    final error = Exception('task failed');
    final trace = StackTrace.current;
    try {
      Failure<String>(error, trace).unwrap();
      fail('Expected unwrap to throw');
    } catch (caught, stackTrace) {
      expect(caught, same(error));
      expect(stackTrace.toString(), trace.toString());
    }
  });

  test('Failure.unwrap throws the same error when no stack trace was supplied', () {
    final error = Exception('task failed');
    expect(Failure<String>(error).unwrap, throwsA(same(error)));
  });

  group('Cancelled', () {
    test('reports itself as neither success nor error', () {
      const result = Cancelled<String>();
      expect(result.isCancelled, isTrue);
      expect(result.isSuccess, isFalse);
      expect(result.isError, isFalse);
    });

    test('Success and Failure are not cancelled', () {
      expect(const Success<String>('ok').isCancelled, isFalse);
      expect(const Failure<String>('boom').isCancelled, isFalse);
    });

    test('unwrap throws ProgressDialogCancelledException', () {
      expect(
        () => const Cancelled<String>().unwrap(),
        throwsA(isA<ProgressDialogCancelledException>()),
      );
    });

    test('map and flatMap pass cancellation through', () {
      const result = Cancelled<String>();
      expect(result.map((v) => v.length), isA<Cancelled<int>>());
      expect(
        result.flatMap((v) => Success<int>(v.length)),
        isA<Cancelled<int>>(),
      );
    });

    test('instances of the same type are equal', () {
      expect(const Cancelled<String>(), equals(const Cancelled<String>()));
      expect(
        const Cancelled<String>().hashCode,
        equals(const Cancelled<String>().hashCode),
      );
      expect(const Cancelled<String>(), isNot(equals(const Cancelled<int>())));
    });

    test('ProgressDialogResult.cancelled builds a Cancelled', () {
      expect(
          ProgressDialogResult.cancelled<String>(), isA<Cancelled<String>>());
    });
  });

  // A task whose value is legitimately null must not be confused with the
  // absence of a result. `push` resolves with the ProgressDialogResult wrapper,
  // which is never null when the task delivers, so Success(null) survives the
  // `result ?? Cancelled<T>()` fallback intact.
  group('nullable task results', () {
    testWidgets('showProgressDialog returns Success for a Future<Null> task',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<Null>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<Null>(
                    context: context,
                    future: () async {
                      await Future<void>.delayed(
                          const Duration(milliseconds: 100));
                      return null;
                    },
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result, isA<Success<Null>>());
      expect((result as Success<Null>).value, isNull);
      expect(result.isSuccess, isTrue);
      expect(result.isCancelled, isFalse);
      expect(result.unwrap(), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'showProgressDialog reports a null value as Success, not Cancelled',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<String?>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String?>(
                    context: context,
                    future: () async {
                      await Future<void>.delayed(
                          const Duration(milliseconds: 100));
                      return null;
                    },
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result, const Success<String?>(null));
      expect(result.isCancelled, isFalse);
      expect(result.unwrap(), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'showCupertinoProgressDialog returns Success for a Future<Null> task',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<Null>>();

      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              SchedulerBinding.instance.addPostFrameCallback((_) {
                showCupertinoProgressDialog<Null>(
                  context: context,
                  future: () async {
                    await Future<void>.delayed(
                        const Duration(milliseconds: 100));
                    return null;
                  },
                ).then(completer.complete);
              });
              return Container();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result, isA<Success<Null>>());
      expect((result as Success<Null>).value, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'showProgressDialog returns Cancelled when a nullable task is dismissed',
        (WidgetTester tester) async {
      final taskCompleter = Completer<String?>();
      final completer = Completer<ProgressDialogResult<String?>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<String?>(
                    context: context,
                    future: () => taskCompleter.future,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result, isA<Cancelled<String?>>());
      expect(result.isCancelled, isTrue);
      expect(result.isSuccess, isFalse);
      expect(tester.takeException(), isNull);

      taskCompleter.complete(null);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('showProgressDialog surfaces errors from a Future<Null> task',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<Null>>();

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog<Null>(
                    context: context,
                    future: () async {
                      await Future<void>.delayed(
                          const Duration(milliseconds: 100));
                      throw 'boom';
                    },
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result, isA<Failure<Null>>());
      expect((result as Failure<Null>).error, 'boom');
      expect(tester.takeException(), isNull);
    });

    // Realistic usage: no explicit type argument, T comes from the task's own
    // Future<String?> signature. runtimeType is checked exactly because
    // Success<Null> would satisfy isA<Success<String?>>() by covariance.
    testWidgets('showProgressDialog infers String? from the task signature',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<String?>>();

      Future<String?> nullableTask() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return null;
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog(
                    context: context,
                    future: nullableTask,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result.runtimeType, Success<String?>);
      expect((result as Success<String?>).value, isNull);
      expect(result.isSuccess, isTrue);
      expect(result.isCancelled, isFalse);
      expect(result.unwrap(), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showProgressDialog carries a non-null value on a String? task',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<String?>>();

      Future<String?> nullableTask() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return 'ok';
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog(
                    context: context,
                    future: nullableTask,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result.runtimeType, Success<String?>);
      expect(result, const Success<String?>('ok'));
      expect(result.unwrap(), 'ok');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'showProgressDialog infers String? when a nullable task is dismissed',
        (WidgetTester tester) async {
      final taskCompleter = Completer<String?>();
      final completer = Completer<ProgressDialogResult<String?>>();

      Future<String?> nullableTask() => taskCompleter.future;

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showProgressDialog(
                    context: context,
                    future: nullableTask,
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      final result = await completer.future;
      expect(result.runtimeType, Cancelled<String?>);
      expect(result.isCancelled, isTrue);
      expect(tester.takeException(), isNull);

      taskCompleter.complete(null);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test('a null Success is distinguishable from Cancelled', () {
      const success = Success<String?>(null);
      const cancelled = Cancelled<String?>();

      expect(success, isNot(equals(cancelled)));
      expect(success.isSuccess, isTrue);
      expect(success.isCancelled, isFalse);
      expect(cancelled.isSuccess, isFalse);
      expect(cancelled.isCancelled, isTrue);
    });

    test('map and flatMap carry a null value through', () {
      const success = Success<String?>(null);

      expect(success.map((v) => v?.length), const Success<int?>(null));
      expect(
        success.flatMap((v) => Success<int?>(v?.length)),
        const Success<int?>(null),
      );
    });
  });

  // showAdaptiveProgressDialog must follow the target platform reported by the
  // theme, the way Flutter's own showAdaptiveDialog does — not the host OS the
  // process happens to be running on.
  group('adaptive platform selection', () {
    Future<Completer<void>> pumpAdaptive(
        WidgetTester tester, TargetPlatform platform, {Color? barrierColor}) async {
      final task = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showAdaptiveProgressDialog<void>(
                    context: context,
                    future: () => task.future,
                    barrierColor: barrierColor,
                  ).ignore();
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      return task;
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS, TargetPlatform.android]) {
      testWidgets('forwards a custom barrier color on $platform', (WidgetTester tester) async {
        const color = Color(0x80445566);
        final task = await pumpAdaptive(tester, platform, barrierColor: color);
        final indicator = find.byWidgetPredicate(
          (widget) => widget is CupertinoActivityIndicator || widget is CircularProgressIndicator,
        );
        expect(ModalRoute.of(tester.element(indicator))!.barrierColor, color);
        task.complete();
        await tester.pumpAndSettle();
      });
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
      testWidgets('uses a Cupertino dialog on $platform',
          (WidgetTester tester) async {
        final task = await pumpAdaptive(tester, platform);

        expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        task.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.fuchsia,
      TargetPlatform.linux,
      TargetPlatform.windows,
    ]) {
      testWidgets('uses a Material dialog on $platform',
          (WidgetTester tester) async {
        final task = await pumpAdaptive(tester, platform);

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(CupertinoActivityIndicator), findsNothing);

        task.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('returns a result like the non-adaptive variants',
        (WidgetTester tester) async {
      final completer = Completer<ProgressDialogResult<String>>();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Material(
            child: Builder(
              builder: (context) {
                SchedulerBinding.instance.addPostFrameCallback((_) {
                  showAdaptiveProgressDialog<String>(
                    context: context,
                    future: () async {
                      await Future<void>.delayed(
                          const Duration(milliseconds: 100));
                      return 'ok';
                    },
                  ).then(completer.complete);
                });
                return Container();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(await completer.future, const Success<String>('ok'));
      expect(tester.takeException(), isNull);
    });
  });
}

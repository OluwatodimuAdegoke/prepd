import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/main.dart';
import 'package:prepd/providers/focus_timer.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/providers/planner_provider.dart';
import 'package:prepd/services/flip_detector.dart';
import 'package:prepd/services/reminders.dart';
import 'package:prepd/theme/app_theme.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppText.useGoogleFonts = false;
  });

  testWidgets('face down for a second counts; a quick nudge does not', (
    tester,
  ) async {
    final z = StreamController<double>();
    final seen = <bool>[];
    final sub = faceDownFrom(z.stream).listen(seen.add);
    Future<void> feed(double v, int ms) async {
      for (var t = 0; t < ms; t += 100) {
        z.add(v);
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await feed(-9.8, 400); // put down briefly
    await feed(0.5, 700); // picked straight back up
    expect(seen, [false]);
    await feed(-9.7, 1300); // left face down
    expect(seen, [false, true]);
    await feed(-9.6, 1000);
    expect(seen, [false, true]); // no repeats
    await feed(2.0, 700); // lifted
    expect(seen, [false, true, false]);
    unawaited(sub.cancel());
    unawaited(z.close());
  });

  testWidgets('flip starts focus on Study; lifting pauses and counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final flips = StreamController<bool>.broadcast();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [faceDownProvider.overrideWithValue(flips.stream)],
        child: const SlideToNotesApp(),
      ),
    );
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await c.read(authProvider.notifier).signInWithApple();
    await tester.pumpAndSettle();

    // Not on Study: a flip does nothing.
    flips.add(true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.read(focusTimerProvider).running, isFalse);
    flips.add(false);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey('nav-Study')));
    await tester.pumpAndSettle();
    expect(find.text('Flip to focus'), findsOneWidget);

    flips.add(true);
    await tester.pump(const Duration(minutes: 10));
    expect(c.read(focusTimerProvider).running, isTrue);

    flips.add(false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.read(focusTimerProvider).running, isFalse);
    expect(c.read(focusTimerProvider).pickups, 1);
    final left = c.read(focusTimerProvider).remaining;
    await tester.pump(const Duration(minutes: 2));
    expect(c.read(focusTimerProvider).remaining, left); // paused

    flips.add(true);
    await tester.pump(const Duration(minutes: 5));
    expect(c.read(focusTimerProvider).running, isTrue);
    final before = c.read(plannerProvider).focus.length;
    c.read(focusTimerProvider.notifier).stop();
    await tester.pump();
    final logged = c.read(plannerProvider).focus;
    expect(logged.length, before + 1);
    expect(logged.last.pickups, 1);
    expect(logged.last.minutes, 15);

    // Switched off: flips are ignored.
    c
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(flipToFocus: false));
    await tester.pump();
    flips.add(true);
    await tester.pump(const Duration(seconds: 1));
    expect(c.read(focusTimerProvider).running, isFalse);
    await flips.close();
  });

  testWidgets('time up: alarm, finish card, break, next round', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: SlideToNotesApp()));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await c.read(authProvider.notifier).signInWithApple();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-Study')));
    await tester.pumpAndSettle();
    final alarms = c.read(remindersProvider) as FakeReminders;
    final timer = c.read(focusTimerProvider.notifier);

    timer.setLength(const Duration(minutes: 25));
    timer.start();
    await tester.pump();
    expect(alarms.alarm?.title, startsWith('Focus done'));
    final end = alarms.alarm!.at;

    // Pausing cancels the alarm; resuming sets it for the new end.
    timer.pause();
    expect(alarms.alarm, isNull);
    await tester.pump(const Duration(minutes: 3));
    timer.start();
    await tester.pump();
    expect(alarms.alarm!.at.isAfter(end), isTrue);

    await tester.pump(const Duration(minutes: 25, seconds: 2));
    await tester.pump();
    expect(c.read(focusTimerProvider).finished?.minutes, 25);
    expect(alarms.shown.last, startsWith('Focus done'));
    expect(find.text('25 min done'), findsOneWidget);

    await tester.tap(find.text('Take a 10 min break'));
    await tester.pump();
    expect(c.read(focusTimerProvider).isBreak, isTrue);
    expect(alarms.alarm?.title, 'Break’s over');
    await tester.pump(const Duration(minutes: 10, seconds: 2));
    await tester.pump();
    expect(find.text('Break’s over'), findsWidgets);
    // Breaks aren't logged as study time.
    final logged = c.read(plannerProvider).focus.where((f) => f.done).length;

    await tester.tap(find.text('Start 25 min'));
    await tester.pump();
    final t = c.read(focusTimerProvider);
    expect(t.isBreak, isFalse);
    expect(t.running, isTrue);
    expect(t.total, const Duration(minutes: 25));
    expect(c.read(plannerProvider).focus.where((f) => f.done).length, logged);
    timer.stop();
    await tester.pump();
  });
}

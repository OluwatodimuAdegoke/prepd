import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/data/sample_semester.dart';
import 'package:prepd/main.dart';
import 'package:prepd/models/planner.dart';
import 'package:prepd/models/planner_serialization.dart';
import 'package:prepd/models/serialization.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/providers/planner_provider.dart';
import 'package:prepd/screens/today/today_screen.dart';
import 'package:prepd/theme/app_theme.dart';

bool _nested(Object? v) {
  if (v is List) return v.any((x) => x is List || _nested(x));
  if (v is Map) return v.values.any(_nested);
  return false;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppText.useGoogleFonts = false;
  });

  test('a believable semester, all marked as sample', () {
    final s = SampleSemester(DateTime(2026, 11, 18, 9));
    expect(s.topics, hasLength(5));
    expect(s.deadlines.length, greaterThan(90));
    expect(s.notes.length, greaterThanOrEqualTo(10));
    final ids = [
      s.term.id,
      ...s.topics.map((t) => t.id),
      ...s.deadlines.map((d) => d.id),
      ...s.focus.map((f) => f.id),
      ...s.notes.map((n) => n.id),
    ];
    expect(ids.every((i) => i.startsWith(prefix)), isTrue);
    expect(ids.toSet().length, ids.length);
    // Mostly done in the past, a few overdue, plenty ahead.
    final now = DateTime(2026, 11, 18, 9);
    final past = s.deadlines.where(
      (d) => d.due != null && d.due!.isBefore(now),
    );
    expect(past.where((d) => !d.done), isNotEmpty);
    expect(past.where((d) => d.done).length, greaterThan(past.length ~/ 2));
    expect(
      s.deadlines.where((d) => d.due?.isAfter(now) ?? false).length,
      greaterThan(20),
    );
    expect(s.deadlines.any((d) => d.tba), isTrue);
    expect(
      s.deadlines.where((d) => d.type == ItemType.exam).length,
      greaterThanOrEqualTo(10),
    );
    // Everything stores cleanly.
    for (final d in s.deadlines) {
      expect(_nested(deadlineToJson(d)), isFalse);
    }
    for (final n in s.notes) {
      expect(_nested(noteToJson(n)), isFalse);
    }
  });

  testWidgets('fill, then remove only the sample', (tester) async {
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
    final ownDeadlines = c.read(plannerProvider).deadlines.length;
    final ownTopics = c.read(libraryProvider).topics.length;

    final ref = tester.element(find.byType(TodayScreen)) as WidgetRef;
    await tester.runAsync(() => fillSampleSemester(ref));
    await tester.pumpAndSettle();
    expect(c.read(libraryProvider).topics.length, ownTopics + 5);
    expect(
      c.read(plannerProvider).deadlines.length,
      greaterThan(ownDeadlines + 90),
    );
    expect(c.read(plannerProvider).term!.id, '${prefix}term');

    await tester.runAsync(() => removeSampleSemester(ref));
    await tester.pumpAndSettle();
    expect(c.read(libraryProvider).topics.length, ownTopics);
    expect(c.read(plannerProvider).deadlines.length, ownDeadlines);
  });
}

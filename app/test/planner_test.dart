import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/data/planner_sample.dart';
import 'package:prepd/main.dart';
import 'package:prepd/models/planner.dart';
import 'package:prepd/providers/focus_timer.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/providers/planner_provider.dart';
import 'package:prepd/router.dart';
import 'package:prepd/services/syllabus_reader.dart';
import 'package:prepd/theme/app_theme.dart';

Future<ProviderContainer> _signedIn(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: SlideToNotesApp()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  await container.read(authProvider.notifier).signInWithApple();
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppText.useGoogleFonts = false;
  });

  group('planner rules', () {
    // A Wednesday at 10:20, during MAT 472 (Mon/Wed 10:00–11:15).
    final wed = DateTime(2026, 11, 18, 10, 20);
    final plan = PlannerSample.state(wed);

    test('the class on now is where Snap puts slides', () {
      expect(plan.classAt(wed), 't-ma');
      expect(plan.classAt(DateTime(2026, 11, 18, 12, 0)), isNull);
      // 10 minutes early still counts.
      expect(plan.classAt(DateTime(2026, 11, 18, 8, 52)), 't-ds');
    });

    test('a day plan mixes classes, focus and deadlines in time order', () {
      final day = plan.planFor(wed, (id) => id);
      expect(day.map((e) => e.type), [
        ItemType.classSession, // CSC 211 9:00
        ItemType.classSession, // MAT 472 10:00
        ItemType.focus, // review 16:00
        ItemType.assignment, // Lab 5 23:59
      ]);
      final times = day.map((e) => e.time).toList();
      expect([...times]..sort(), times);
    });

    test('no classes on a break day', () {
      expect(plan.term!.isBreak(DateTime(2026, 12, 2)), isTrue);
      expect(plan.classesOn(DateTime(2026, 12, 2)), isEmpty);
    });

    test('due soon skips done and TBA items', () {
      final soon = plan.dueWithin(wed, 7);
      expect(soon.any((d) => d.done), isFalse);
      expect(soon.any((d) => d.tba), isFalse);
      expect(soon.map((d) => d.id), containsAll(['d-lab5', 'd-mid']));
    });
  });

  testWidgets('Today shows the plan; + opens Quick add', (tester) async {
    await _signedIn(tester);
    expect(find.text('Today’s plan'), findsOneWidget);
    expect(find.textContaining('Lab 5: hash tables'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('quick-add')));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
    expect(find.text('Snap slides'), findsOneWidget);
    expect(find.text('Add a deadline'), findsOneWidget);
    expect(find.text('Add a course'), findsOneWidget);
  });

  testWidgets('tabs: Courses, Calendar and Study open', (tester) async {
    await _signedIn(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Courses')));
    await tester.pumpAndSettle();
    expect(find.text('MAT 472'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('nav-Calendar')));
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('nav-Study')));
    await tester.pumpAndSettle();
    expect(find.text('Start focus'), findsOneWidget);
  });

  testWidgets('a course page lists its deadlines; tick one done', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/t-ma');
    await tester.pumpAndSettle();
    expect(find.text('Numerical Analysis'), findsOneWidget);
    expect(find.text('Midterm'), findsOneWidget);
    await tester.tap(find.byTooltip('Mark Homework 8: splines done'));
    await tester.pumpAndSettle();
    expect(c.read(plannerProvider).deadline('d-hw8')!.done, isTrue);
  });

  testWidgets('add a deadline from the form', (tester) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/deadline/new?course=t-os');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('deadline-title')),
      'Project 4: paging',
    );
    // Came from a course page: only that course is shown.
    expect(find.text('CSC 414 · Operating Systems'), findsOneWidget);
    expect(find.text('MAT 472'), findsNothing);
    await tester.tap(find.text('Project'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add deadline'));
    await tester.pumpAndSettle();
    final added = c
        .read(plannerProvider)
        .deadlines
        .where((d) => d.title == 'Project 4: paging');
    expect(added.single.topicId, 't-os');
    expect(added.single.type, ItemType.project);
  });

  testWidgets('focus timer counts down and logs the minutes', (tester) async {
    final c = await _signedIn(tester);
    final before = c.read(plannerProvider).focus.length;
    c.read(focusTimerProvider.notifier).setLength(const Duration(minutes: 25));
    c.read(focusTimerProvider.notifier).start();
    await tester.pump(const Duration(minutes: 3));
    expect(c.read(focusTimerProvider).remaining, const Duration(minutes: 22));
    c.read(focusTimerProvider.notifier).stop();
    final logged = c.read(plannerProvider).focus;
    expect(logged.length, before + 1);
    expect(logged.last.minutes, 3);
    expect(c.read(focusTimerProvider).started, isFalse);
  });

  testWidgets('syllabus review saves a course with its deadlines', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/review');
    await tester.pumpAndSettle();
    // Untick the vague project.
    await tester.scrollUntilVisible(
      find.text('Final project: motor build'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear the bottom Save bar.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Final project: motor build'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save course + 5 deadlines'));
    await tester.pumpAndSettle();
    final lib = c.read(libraryProvider);
    final phy = lib.topics.firstWhere((t) => t.code == 'PHY 201');
    expect(c.read(plannerProvider).deadlinesFor(phy.id), hasLength(5));
    expect(c.read(plannerProvider).course(phy.id)!.meetings, hasLength(3));
    expect(find.text('Electricity and Magnetism'), findsOneWidget);
  });

  testWidgets('Choose PDF reads the syllabus and opens the review', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/add');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose PDF'));
    await tester.pump();
    expect(find.text('Reading your syllabus'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Reading your syllabus'), findsNothing);
    expect(find.text('Check what we found'), findsOneWidget);
    expect(find.text('PHY 201 · Electricity and Magnetism'), findsOneWidget);
  });

  testWidgets('a real result with no code or dates still saves', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    final result = syllabusFromJson({
      'code': '',
      'name': 'Organic Chemistry',
      'meetings': [],
      'weights': [],
      'items': [
        {'type': 'exam', 'title': 'Midterm', 'date': '', 'unsure': true},
      ],
    });
    c.read(routerProvider).push('/course/review', extra: result);
    await tester.pumpAndSettle();
    expect(find.text('OC · Organic Chemistry'), findsOneWidget);
    expect(find.text('No date given · add it when you know'), findsOneWidget);
    expect(find.textContaining('Sample result'), findsNothing);
    await tester.tap(find.text('Save course + 1 deadline'));
    await tester.pumpAndSettle();
    final oc = c.read(libraryProvider).topics.firstWhere((t) => t.code == 'OC');
    expect(
      c.read(plannerProvider).deadlinesFor(oc.id).single.needsCheck,
      isTrue,
    );
  });

  testWidgets('add a course by typing it in, with class times', (tester) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/add');
    await tester.pumpAndSettle();
    expect(find.text('Have the syllabus?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('course-code')),
      'ECO 110',
    );
    await tester.enterText(
      find.byKey(const ValueKey('course-name')),
      'Microeconomics',
    );
    await tester.scrollUntilVisible(
      find.text('Mon'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Mon'));
    await tester.tap(find.text('Wed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add course'));
    await tester.pumpAndSettle();
    final eco = c
        .read(libraryProvider)
        .topics
        .firstWhere((t) => t.code == 'ECO 110');
    final info = c.read(plannerProvider).course(eco.id)!;
    expect(info.meetings.map((m) => m.weekday), [1, 3]);
    expect(info.meetings.first.start, 9 * 60);
    expect(find.text('Microeconomics'), findsOneWidget);
  });

  testWidgets('a course page has the nav; a tab tap goes straight home', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/t-ma');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/deadline/d-mid');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Today')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-Today')));
    await tester.pumpAndSettle();
    expect(find.text('Today’s plan'), findsOneWidget);
    expect(c.read(routerProvider).state.matchedLocation, '/');
  });

  testWidgets('write a new note in a course and rename it', (tester) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/course/t-ds');
    await tester.pumpAndSettle();
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    expect(find.text('Untitled note'), findsOneWidget);
    await tester.tap(find.text('Untitled note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Graph search');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    final notes = c.read(libraryProvider).notesFor('t-ds');
    expect(notes.any((n) => n.title == 'Graph search'), isTrue);
  });

  testWidgets('calendar: Day grid plans focus in free time; Month shows days', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Calendar')));
    await tester.pumpAndSettle();
    // Opens on Agenda: today first, the grid folds to a week.
    expect(find.text('TODAY  '), findsNothing);
    expect(find.textContaining('TODAY'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('agenda-handle')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Show the whole month'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cal-day')));
    await tester.pumpAndSettle();
    // Tomorrow always has free time ahead.
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    final before = c.read(plannerProvider).focus.length;
    await tester.tap(find.text('+ Plan focus').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to calendar'));
    await tester.pumpAndSettle();
    final focus = c.read(plannerProvider).focus;
    expect(focus.length, before + 1);
    expect(focus.last.done, isFalse);

    await tester.tap(find.byKey(const ValueKey('cal-month')));
    await tester.pumpAndSettle();
    expect(find.text('MON'), findsOneWidget);
    // The sample midterm is 6 days out; Month shows tomorrow's month, so
    // late in a month the midterm is on the next page.
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final midterm = DateTime(now.year, now.month, now.day + 6);
    if (midterm.month != tomorrow.month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Midterm'), findsWidgets);
  });

  testWidgets('change your name in Profile; Today greets you by it', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit your name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Todi A');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Todi A'), findsOneWidget);
    c.read(routerProvider).go('/');
    await tester.pumpAndSettle();
    expect(find.textContaining('Hey Todi,'), findsOneWidget);
  });

  testWidgets('the bell opens Coming up with the next reminders', (
    tester,
  ) async {
    await _signedIn(tester);
    await tester.tap(find.byKey(const ValueKey('bell')));
    await tester.pumpAndSettle();
    expect(find.text('Coming up'), findsWidgets);
    expect(find.textContaining('Midterm'), findsWidgets);
  });

  testWidgets('Study in landscape fits without scrolling', (tester) async {
    await _signedIn(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Study')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844 * 3, 390 * 3);
    await tester.pumpAndSettle();
    expect(find.text('Start focus'), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Study')), findsNothing);
    expect(find.byType(Scrollable), findsNothing);
    await tester.tap(find.text('Start focus'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Pause'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('start a new term, then switch back to the old one', (
    tester,
  ) async {
    final c = await _signedIn(tester);
    final old = c.read(plannerProvider).term!;
    c.read(routerProvider).push('/terms');
    await tester.pumpAndSettle();
    expect(find.text(old.name), findsOneWidget);
    expect(find.text('Viewing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('new-term')));
    await tester.pumpAndSettle();
    expect(find.textContaining('new term'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final now = c.read(plannerProvider).term!;
    expect(now.id, isNot(old.id));
    expect(now.start.isAfter(old.end), isTrue);
    expect(now.start.weekday, DateTime.monday);
    // The new term has no courses yet; the old term's are still there.
    c.read(routerProvider).go('/courses');
    await tester.pumpAndSettle();
    expect(find.text('MAT 472'), findsNothing);
    c.read(plannerProvider.notifier).selectTerm(old.id);
    await tester.pumpAndSettle();
    expect(find.text('MAT 472'), findsWidgets);
  });
}

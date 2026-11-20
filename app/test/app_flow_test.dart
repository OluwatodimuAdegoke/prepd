import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/data/mock_data.dart';
import 'package:prepd/main.dart';
import 'package:prepd/models/models.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/router.dart';
import 'package:prepd/screens/settings/settings_screen.dart';
import 'package:prepd/services/reminders.dart';
import 'package:prepd/theme/app_theme.dart';
import 'package:prepd/theme/palettes.dart';
import 'package:prepd/widgets/blocks/block_view.dart';

/// Phone-sized surface so layouts behave as on a real device.
Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<ProviderContainer> _signedIn(WidgetTester tester) async {
  await _phone(tester);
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

  testWidgets('search stays visible with the keyboard up', (tester) async {
    final c = await _signedIn(tester);
    c.read(routerProvider).push('/search');
    await tester.pumpAndSettle();
    // A phone keyboard takes about 300 pt.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, greaterThan(30));
    expect(field.top, greaterThanOrEqualTo(0));
    await tester.enterText(find.byType(TextField), 'round');
    await tester.pumpAndSettle();
    expect(find.text('CPU scheduling'), findsWidgets);
    expect(find.byKey(const ValueKey('nav-Today')), findsNothing);
  });

  testWidgets('sign in from welcome lands on Today', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(const ProviderScope(child: SlideToNotesApp()));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);

    await tester.ensureVisible(find.text('Get started'));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with Apple'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm you’re 13 or older first'), findsOneWidget);

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.ensureVisible(find.text('Continue with Apple'));
    await tester.tap(find.text('Continue with Apple'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hey Ada,'), findsOneWidget);
    expect(find.text('Today’s plan'), findsOneWidget);
  });

  testWidgets('generate turns waiting slides into a note', (tester) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/generating/t-os');
    await tester.pumpAndSettle();
    expect(find.text('Reading slides'), findsOneWidget);

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Your note is ready'), findsOneWidget);
    expect(container.read(libraryProvider).waitingFor('t-os'), isEmpty);
    expect(container.read(settingsProvider).notesLeft, 3);

    await tester.tap(find.text('Text only'));
    await tester.ensureVisible(find.text('Open note'));
    await tester.tap(find.text('Open note'));
    await tester.pumpAndSettle();
    expect(find.text('Page replacement'), findsWidgets);
  });

  testWidgets('notify me closes the page and the note still gets made', (
    tester,
  ) async {
    final container = await _signedIn(tester);
    final router = container.read(routerProvider);
    router.push('/generating/t-os');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Notify me when ready'));
    await tester.tap(find.text('Notify me when ready'));
    await tester.pumpAndSettle();
    expect(find.text('Notify me when ready'), findsNothing);
    expect(router.state.matchedLocation, isNot(startsWith('/generating')));

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(container.read(libraryProvider).waitingFor('t-os'), isEmpty);
    expect(container.read(settingsProvider).notesLeft, 3);
    final reminders = container.read(remindersProvider) as FakeReminders;
    expect(reminders.shown, contains('Your note is ready'));
    expect(reminders.lastRoute, startsWith('/keep/'));
    expect(find.text('Your note is ready'), findsNothing, reason: 'no jump');
  });

  testWidgets('opening the page again follows the same job', (tester) async {
    final container = await _signedIn(tester);
    final router = container.read(routerProvider);
    router.push('/generating/t-os');
    await tester.pump(const Duration(seconds: 2));
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Notify me when ready'), findsNothing);
    router.push('/generating/t-os');
    await tester.pump();
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('Your note is ready'), findsOneWidget);
    expect(container.read(settingsProvider).notesLeft, 3, reason: 'one note');
    final reminders = container.read(remindersProvider) as FakeReminders;
    expect(reminders.shown, isEmpty, reason: 'the page was open');
  });

  testWidgets('a failed generation keeps the slides', (tester) async {
    final container = await _signedIn(tester);
    container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(simulateFailure: true));
    container.read(routerProvider).push('/generating/t-os');
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(
      container.read(routerProvider).state.matchedLocation,
      '/failed/t-os',
    );
    expect(find.text('All 18 slides are safe'), findsOneWidget);
    expect(container.read(libraryProvider).waitingFor('t-os'), hasLength(18));
  });

  testWidgets('every sample note renders all its blocks', (tester) async {
    final container = await _signedIn(tester);
    final notes = container.read(libraryProvider).notes;
    expect(
      notes.map((n) => n.id),
      containsAll(MockData.notes().map((n) => n.id)),
    );
    for (final note in notes) {
      for (var i = 0; i < note.sections.length; i++) {
        if (!note.sections[i].expanded) {
          container.read(libraryProvider.notifier).toggleSection(note.id, i);
        }
      }
      container.read(routerProvider).push('/note/${note.id}');
      await tester.pumpAndSettle();
      // Scroll to the end so every block is built at least once.
      await tester.dragUntilVisible(
        find.text(
          'Generated from slide photos; check against the original slides.',
        ),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      expect(tester.takeException(), isNull, reason: note.title);
      expect(find.byType(BlockView), findsWidgets);
      container.read(routerProvider).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('switching palette recolors the app', (tester) async {
    final container = await _signedIn(tester);
    expect(AppPalette.current, AppPalette.coral);
    container.read(routerProvider).go('/settings');
    await tester.pumpAndSettle();
    final appearance = find.text('Appearance');
    await tester.scrollUntilVisible(
      appearance,
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // Clear the nav bar.
    await tester.drag(
      find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Paper & Ink palette'));
    await tester.pumpAndSettle();
    expect(AppPalette.current, AppPalette.paper);
    final themed = tester.element(find.byType(SettingsScreen));
    expect(Theme.of(themed).scaffoldBackgroundColor, AppPalette.paper.bg);
  });

  testWidgets('Profile shows the signed-in name and email', (tester) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).go('/settings');
    await tester.pumpAndSettle();
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('ada@school.edu'), findsOneWidget);
    expect(find.textContaining('Your name'), findsNothing);
  });

  testWidgets('select two slides and generate a note from just those', (
    tester,
  ) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/topic/t-os');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    final cells = find.bySemanticsLabel(
      RegExp(r'^Slide \d+, not in a note yet'),
    );
    await tester.tap(cells.at(0));
    await tester.tap(cells.at(1));
    await tester.pump();
    expect(find.text('2 of 18 selected'.toUpperCase()), findsOneWidget);
    await tester.tap(find.text('Generate · 2'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Your note is ready'), findsOneWidget);
    expect(find.textContaining('2 slides became'), findsOneWidget);
    expect(container.read(libraryProvider).waitingFor('t-os'), hasLength(16));
  });

  testWidgets('tap text to edit it, make it bold, then undo', (tester) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/note/n-ll');
    await tester.pumpAndSettle();
    // Key points callout isn't editable; add a block and type into it.
    await tester.tap(find.byTooltip('Add a block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Heads are fast');
    final field = tester.widget<TextField>(find.byType(TextField));
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.tap(find.byTooltip('Bold'));
    await tester.pump();
    expect(field.controller!.text, '**Heads** are fast');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    Note note() => container.read(libraryProvider).note('n-ll')!;
    final added = note().blocks.whereType<ParagraphBlock>().last;
    expect(added.text, '**Heads** are fast');
    expect(
      find.textContaining('Heads are fast', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(
      note().blocks.whereType<ParagraphBlock>().any(
        (b) => b.text.contains('Heads'),
      ),
      isFalse,
    );
  });

  testWidgets('edit a table: change a cell and add a row', (tester) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/note/n-ll/table/b-ll-cost');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'O(1)').first,
      'O(1) fast',
    );
    await tester.tap(find.text('Row'));
    await tester.pump();
    final cells = find.byType(TextField);
    final n = tester.widgetList(cells).length;
    await tester.enterText(cells.at(n - 3), 'Delete head');
    await tester.enterText(cells.at(n - 2), 'O(n)');
    await tester.enterText(cells.at(n - 1), 'O(1)');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final table = container
        .read(libraryProvider)
        .note('n-ll')!
        .blocks
        .whereType<TableBlock>()
        .single;
    expect(table.rows, hasLength(4));
    expect(table.rows.first[1], 'O(1) fast');
    expect(table.rows.last, ['Delete head', 'O(n)', 'O(1)']);
    expect(table.edited, isTrue);
    expect(table.sources.single.slide, 9);
  });

  testWidgets('a formula warns about bad LaTeX and saves once fixed', (
    tester,
  ) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/note/n-newton/math/b-nw-rule');
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, r'x = \frac{1}{');
    await tester.pump();
    expect(find.textContaining('Can’t show this yet'), findsOneWidget);
    await tester.enterText(field, r'x = \frac{1}{2}');
    await tester.pump();
    expect(find.textContaining('Can’t show this yet'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final m = container
        .read(libraryProvider)
        .note('n-newton')!
        .blocks
        .whereType<MathBlock>()
        .single;
    expect(m.latex, r'x = \frac{1}{2}');
  });

  testWidgets('add a code block from the + menu', (tester) async {
    final container = await _signedIn(tester);
    container.read(routerProvider).push('/note/n-cpu');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add a block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Code'));
    await tester.pumpAndSettle();
    expect(find.text('New code'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'print("hi")');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final note = container.read(libraryProvider).note('n-cpu')!;
    expect(note.blocks.whereType<CodeBlock>().single.code, 'print("hi")');
    expect(container.read(routerProvider).state.uri.path, '/note/n-cpu');
  });

  test('chemical equations get subscripts', () {
    expect(chemistryText(r'\ce{2H2 + O2 -> 2H2O}'), '2H₂ + O₂ → 2H₂O');
  });
}

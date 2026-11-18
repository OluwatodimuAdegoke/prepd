import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/data/mock_data.dart';
import 'package:prepd/models/models.dart';
import 'package:prepd/providers/edit_history.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/widgets/blocks/inline_text.dart';
import 'package:prepd/widgets/blocks/layered_graph.dart';

void main() {
  group('inline markup', () {
    test('bold, italic and highlight are read; markers are hidden', () {
      const text = 'A **bold** and *slanted* and ==marked== word';
      expect(plainText(text), 'A bold and slanted and marked word');
      final runs = parseInline(text).where((r) => !r.marker).toList();
      expect(runs.firstWhere((r) => r.text == 'bold').bold, isTrue);
      expect(runs.firstWhere((r) => r.text == 'slanted').italic, isTrue);
      expect(runs.firstWhere((r) => r.text == 'marked').highlight, isTrue);
    });

    test('a lone star stays a star', () {
      expect(plainText('a * b = c'), 'a * b = c');
    });

    test('toggle wraps a selection, and unwraps it again', () {
      final c = MarkupController(text: 'hit rate')
        ..selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      c.toggle(Mark.bold);
      expect(c.text, '**hit** rate');
      c.toggle(Mark.bold);
      expect(c.text, 'hit rate');
    });

    test('an old highlight field becomes inline markup when edited', () {
      const b = ParagraphBlock(
        id: 'p',
        text: 'Shorter wait is better.',
        highlight: 'Shorter wait',
      );
      expect(editableText(b), '==Shorter wait== is better.');
    });
  });

  group('editing a note', () {
    late ProviderContainer c;
    LibraryNotifier lib() => c.read(libraryProvider.notifier);
    Note note() => c.read(libraryProvider).note('n-cpu')!;

    setUp(() async {
      c = ProviderContainer();
      c.read(libraryProvider);
      await Future<void>.delayed(Duration.zero);
    });
    tearDown(() => c.dispose());

    test('insert, move, delete, then undo all the way back and redo', () {
      final original = note().blocks.map((b) => b.id).toList();
      lib().insertBlock(
        'n-cpu',
        const ParagraphBlock(id: 'new', text: 'Mine'),
        section: 0,
      );
      expect(note().blocks.map((b) => b.id), contains('new'));
      lib().moveBlock('n-cpu', 'new', -1);
      expect(note().sections[0].blocks.first.id, 'new');
      lib().deleteBlock('n-cpu', 'new');
      expect(note().blocks.map((b) => b.id), original);
      expect(c.read(editHistoryProvider)['n-cpu'], (3, 0));

      lib().undo('n-cpu');
      expect(note().sections[0].blocks.first.id, 'new');
      lib().undo('n-cpu');
      lib().undo('n-cpu');
      expect(note().blocks.map((b) => b.id), original);
      expect(c.read(editHistoryProvider)['n-cpu'], (0, 3));
      lib().redo('n-cpu');
      expect(note().blocks.map((b) => b.id), contains('new'));
    });

    test('edited text keeps its slide link and is marked as yours', () {
      final edited = withEditedText(
        const ParagraphBlock(id: 'p', text: 'old', sources: [SourceRef(3)]),
        'new **text**',
      );
      expect(edited, isA<ParagraphBlock>());
      expect((edited as ParagraphBlock).text, 'new **text**');
      expect(edited.sources.single.slide, 3);
      expect(edited.edited, isTrue);
    });

    test('section titles can be renamed', () {
      lib().renameSection('n-cpu', 0, 'Scheduling algorithms');
      expect(note().sections[0].title, 'Scheduling algorithms');
    });
  });

  group('diagram layout', () {
    test('branches share a row and loops are found', () {
      final d = MockData.pageReplacement(
        'x',
      ).blocks.whereType<DiagramBlock>().single;
      final layout = GraphLayout.of(d);
      // req, check, (use | fault), evict (+ a waypoint), load
      expect(layout.rows.first, ['req']);
      expect(
        layout.rows[2].where((id) => !GraphLayout.isWaypoint(id)),
        containsAll(['use', 'fault']),
      );
      expect(layout.backEdges.single.label, 'retry');
      // fault → load skips a row, so it bends around a waypoint.
      final skip = layout.chains.entries.firstWhere(
        (e) => e.key.from == 'fault' && e.key.to == 'load',
      );
      expect(skip.value.where(GraphLayout.isWaypoint), hasLength(1));
    });
  });
}

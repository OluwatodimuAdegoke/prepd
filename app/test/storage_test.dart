import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/data/library_repository.dart';
import 'package:prepd/data/mock_data.dart';
import 'package:prepd/models/models.dart';
import 'package:prepd/models/serialization.dart';

/// Firestore rejects a list directly inside a list.
bool _hasNestedList(Object? v, {bool inList = false}) => switch (v) {
  final List l => inList || l.any((x) => _hasNestedList(x, inList: true)),
  final Map m => m.values.any((x) => _hasNestedList(x)),
  _ => false,
};

void main() {
  group('JSON', () {
    test('every sample note survives a round trip', () {
      final notes = [...MockData.notes(), MockData.pageReplacement('n-pr')];
      for (final n in notes) {
        // Charts are read back as tables.
        final json = noteToJson(withoutCharts(n));
        expect(noteToJson(noteFromJson(n.id, json)), json, reason: n.title);
        expect(
          noteFromJson(n.id, noteToJson(n)).blocks.whereType<ChartBlock>(),
          isEmpty,
        );
      }
    });

    test('topics and slides survive a round trip', () {
      for (final t in MockData.topics) {
        expect(
          topicToJson(topicFromJson(t.id, topicToJson(t))),
          topicToJson(t),
        );
      }
      for (final s in MockData.slides().take(20)) {
        expect(
          slideToJson(slideFromJson(s.id, slideToJson(s))),
          slideToJson(s),
        );
      }
    });

    test('nothing stored has a list inside a list', () {
      for (final n in [...MockData.notes(), MockData.pageReplacement('n-pr')]) {
        expect(_hasNestedList(noteToJson(n)), isFalse, reason: n.title);
      }
    });

    test('an unknown block type becomes a flagged image block', () {
      final b = blockFromJson({'id': 'x', 'type': 'hologram', 'sources': []});
      expect(b, isA<ImageBlock>());
      expect(b.isUnsure, isTrue);
    });
  });

  group('Firestore repository', () {
    late FakeFirebaseFirestore db;
    late FirestoreLibraryRepository repo;

    setUp(() {
      db = FakeFirebaseFirestore();
      repo = FirestoreLibraryRepository(db, 'alice');
    });

    test('a new account gets the sample topic once', () async {
      await repo.setUpNewAccount();
      await repo.setUpNewAccount();
      final topics = await repo.topics().first;
      expect(topics.map((t) => t.code), ['Sample']);
      final slides = await repo.slides().first;
      expect(slides.where((s) => s.waiting), hasLength(18));
      final notes = await repo.notes().first;
      expect(notes.single.title, 'CPU scheduling');
    });

    test('data lives under the signed-in user only', () async {
      await repo.saveTopic(MockData.topics.first);
      final other = FirestoreLibraryRepository(db, 'bob');
      expect(await other.topics().first, isEmpty);
      expect(
        (await db.collection('users').doc('alice').collection('topics').get())
            .docs,
        hasLength(1),
      );
    });

    test('saved notes come back the same, dates included', () async {
      final note = withoutCharts(MockData.pageReplacement('n-1'));
      await repo.saveNote(note);
      final back = (await repo.notes().first).single;
      expect(noteToJson(back), noteToJson(note));
    });

    test('deleting a topic deletes its slides and notes', () async {
      await repo.setUpNewAccount();
      await repo.saveTopic(MockData.topics[1]);
      await repo.deleteTopic('t-os');
      expect((await repo.topics().first).map((t) => t.id), ['t-ds']);
      expect(await repo.slides().first, isEmpty);
      expect(await repo.notes().first, isEmpty);
    });
  });
}

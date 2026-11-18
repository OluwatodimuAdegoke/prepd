import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/data/planner_repository.dart';
import 'package:prepd/data/planner_sample.dart';
import 'package:prepd/models/planner.dart';
import 'package:prepd/models/planner_serialization.dart';

bool _nested(Object? v) {
  if (v is List) return v.any((x) => x is List || _nested(x));
  if (v is Map) return v.values.any(_nested);
  return false;
}

void main() {
  final sample = PlannerSample.state(DateTime(2026, 11, 18, 9));

  test('planner JSON round-trips and has no list inside a list', () {
    final term = sample.terms.single;
    final t2 = termFromJson(term.id, termToJson(term));
    expect(t2.name, term.name);
    expect(t2.breaks.single.start, term.breaks.single.start);

    for (final c in sample.courses) {
      final json = courseToJson(c);
      expect(_nested(json), isFalse);
      final c2 = courseFromJson(c.topicId, json);
      expect(c2.meetings.length, c.meetings.length);
      expect(c2.weights.map((w) => w.percent), c.weights.map((w) => w.percent));
    }

    for (final d in sample.deadlines) {
      final d2 = deadlineFromJson(d.id, deadlineToJson(d));
      expect(d2.title, d.title);
      expect(d2.type, d.type);
      expect(d2.due, d.due);
      expect(d2.weight, d.weight);
      expect(d2.reminders, d.reminders);
      expect(d2.needsCheck, d.needsCheck);
    }
  });

  test('Firestore planner repository saves and reads back', () async {
    final db = FakeFirebaseFirestore();
    final repo = FirestorePlannerRepository(db, 'u1');
    await repo.saveTerm(sample.terms.single);
    for (final c in sample.courses) {
      await repo.saveCourse(c);
    }
    await repo.saveDeadlines(sample.deadlines);
    await repo.saveFocus(sample.focus.first);

    final terms = await repo.terms().first;
    expect(terms.single.start, sample.terms.single.start);
    final deadlines = await repo.deadlines().first;
    expect(deadlines, hasLength(sample.deadlines.length));
    expect(deadlines.firstWhere((d) => d.id == 'd-quiz4').tba, isTrue);

    // Deleting a course takes its deadlines with it.
    await repo.deleteCourse('t-ma');
    final left = await repo.deadlines().first;
    expect(left.any((d) => d.topicId == 't-ma'), isFalse);
    final courses = await repo.courses().first;
    expect(courses.any((c) => c.topicId == 't-ma'), isFalse);
    expect(
      (await repo.focus().first).single.minutes,
      sample.focus.first.minutes,
    );
  });

  test('a new account starts with no term', () async {
    final repo = InMemoryPlannerRepository();
    expect(await repo.terms().first, isEmpty);
    expect(ItemType.deadlineTypes, isNot(contains(ItemType.focus)));
  });
}

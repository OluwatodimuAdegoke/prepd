import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/planner.dart';
import '../models/planner_serialization.dart';
import 'planner_sample.dart';

/// Where terms, course details, deadlines and focus sessions live.
/// PlannerNotifier is the only caller.
abstract class PlannerRepository {
  Stream<List<Term>> terms();
  Stream<List<CourseInfo>> courses();
  Stream<List<Deadline>> deadlines();
  Stream<List<FocusSession>> focus();

  Future<void> saveTerm(Term term);
  Future<void> saveCourse(CourseInfo course);
  Future<void> deleteCourse(String topicId);
  Future<void> saveDeadlines(List<Deadline> deadlines);
  Future<void> deleteDeadline(String id);
  Future<void> saveFocus(FocusSession session);
  Future<void> deleteTerm(String id);
  Future<void> deleteFocus(String id);
}

/// Firestore, under users/{uid}: terms, courses (one doc per topic id),
/// deadlines and focus. Offline persistence makes writes land locally
/// first.
class FirestorePlannerRepository implements PlannerRepository {
  FirestorePlannerRepository(this._db, this.uid);

  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Json> get _user => _db.collection('users').doc(uid);
  CollectionReference<Json> _col(String name) => _user.collection(name);

  /// Timestamps (also inside lists and maps) become DateTimes.
  static Object? _plain(Object? v) => switch (v) {
    final Timestamp t => t.toDate(),
    final Map m => {
      for (final e in m.entries) e.key as String: _plain(e.value),
    },
    final List l => [for (final x in l) _plain(x)],
    _ => v,
  };

  Stream<List<T>> _watch<T>(String col, T Function(String, Json) read) =>
      _col(col).snapshots().map(
        (q) => [for (final d in q.docs) read(d.id, _plain(d.data()) as Json)],
      );

  @override
  Stream<List<Term>> terms() => _watch('terms', termFromJson);
  @override
  Stream<List<CourseInfo>> courses() => _watch('courses', courseFromJson);
  @override
  Stream<List<Deadline>> deadlines() => _watch('deadlines', deadlineFromJson);
  @override
  Stream<List<FocusSession>> focus() => _watch('focus', focusFromJson);

  @override
  Future<void> saveTerm(Term term) =>
      _col('terms').doc(term.id).set(termToJson(term));

  @override
  Future<void> saveCourse(CourseInfo course) =>
      _col('courses').doc(course.topicId).set(courseToJson(course));

  @override
  Future<void> deleteCourse(String topicId) async {
    final due = await _col(
      'deadlines',
    ).where('topicId', isEqualTo: topicId).get();
    final refs = [
      for (final d in due.docs) d.reference,
      _col('courses').doc(topicId),
    ];
    for (var i = 0; i < refs.length; i += 450) {
      final batch = _db.batch();
      for (final r in refs.skip(i).take(450)) {
        batch.delete(r);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> saveDeadlines(List<Deadline> deadlines) async {
    for (var i = 0; i < deadlines.length; i += 450) {
      final batch = _db.batch();
      for (final d in deadlines.skip(i).take(450)) {
        batch.set(_col('deadlines').doc(d.id), deadlineToJson(d));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteDeadline(String id) => _col('deadlines').doc(id).delete();

  @override
  Future<void> saveFocus(FocusSession session) =>
      _col('focus').doc(session.id).set(focusToJson(session));

  @override
  Future<void> deleteTerm(String id) => _col('terms').doc(id).delete();

  @override
  Future<void> deleteFocus(String id) => _col('focus').doc(id).delete();
}

/// Everything in memory: tests, previews and runs without Firebase.
class InMemoryPlannerRepository implements PlannerRepository {
  InMemoryPlannerRepository({
    List<Term> terms = const [],
    List<CourseInfo> courses = const [],
    List<Deadline> deadlines = const [],
    List<FocusSession> focus = const [],
  }) : _terms = [...terms],
       _courses = [...courses],
       _deadlines = [...deadlines],
       _focus = [...focus];

  /// The sample term around [now] (four courses, a dozen deadlines).
  factory InMemoryPlannerRepository.sample(DateTime now) {
    final s = PlannerSample.state(now);
    return InMemoryPlannerRepository(
      terms: s.terms,
      courses: s.courses,
      deadlines: s.deadlines,
      focus: s.focus,
    );
  }

  final List<Term> _terms;
  final List<CourseInfo> _courses;
  final List<Deadline> _deadlines;
  final List<FocusSession> _focus;
  final _changed = StreamController<void>.broadcast();

  Stream<List<T>> _watch<T>(List<T> list) async* {
    yield List.of(list);
    yield* _changed.stream.map((_) => List.of(list));
  }

  void _upsert<T>(List<T> list, T item, String Function(T) id) {
    final i = list.indexWhere((x) => id(x) == id(item));
    i < 0 ? list.add(item) : list[i] = item;
    _changed.add(null);
  }

  @override
  Stream<List<Term>> terms() => _watch(_terms);
  @override
  Stream<List<CourseInfo>> courses() => _watch(_courses);
  @override
  Stream<List<Deadline>> deadlines() => _watch(_deadlines);
  @override
  Stream<List<FocusSession>> focus() => _watch(_focus);

  @override
  Future<void> saveTerm(Term term) async => _upsert(_terms, term, (t) => t.id);
  @override
  Future<void> saveCourse(CourseInfo course) async =>
      _upsert(_courses, course, (c) => c.topicId);

  @override
  Future<void> deleteCourse(String topicId) async {
    _courses.removeWhere((c) => c.topicId == topicId);
    _deadlines.removeWhere((d) => d.topicId == topicId);
    _changed.add(null);
  }

  @override
  Future<void> saveDeadlines(List<Deadline> deadlines) async {
    for (final d in deadlines) {
      _upsert(_deadlines, d, (x) => x.id);
    }
  }

  @override
  Future<void> deleteDeadline(String id) async {
    _deadlines.removeWhere((d) => d.id == id);
    _changed.add(null);
  }

  @override
  Future<void> saveFocus(FocusSession session) async =>
      _upsert(_focus, session, (f) => f.id);

  @override
  Future<void> deleteTerm(String id) async {
    _terms.removeWhere((t) => t.id == id);
    _changed.add(null);
  }

  @override
  Future<void> deleteFocus(String id) async {
    _focus.removeWhere((f) => f.id == id);
    _changed.add(null);
  }
}

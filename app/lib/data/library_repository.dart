import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';
import '../models/serialization.dart';
import 'mock_data.dart';

/// Where topics, slides and notes live. The screens never talk to this
/// directly; LibraryNotifier does.
abstract class LibraryRepository {
  Stream<List<Topic>> topics();
  Stream<List<Slide>> slides();
  Stream<List<Note>> notes();

  Future<void> saveTopic(Topic topic);

  /// Deletes the topic with its slides and notes.
  Future<void> deleteTopic(String topicId);
  Future<void> saveSlides(List<Slide> slides);
  Future<void> deleteSlide(String slideId);
  Future<void> saveNote(Note note);

  /// First sign-in: creates the profile and a sample topic to explore.
  Future<void> setUpNewAccount();
}

/// Firestore, under users/{uid}. Offline persistence is on, so writes land
/// on the phone first and sync when there's a connection; snapshots fire
/// straight away from the local cache.
class FirestoreLibraryRepository implements LibraryRepository {
  FirestoreLibraryRepository(this._db, this.uid);

  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Json> get _user => _db.collection('users').doc(uid);
  CollectionReference<Json> get _topics => _user.collection('topics');
  CollectionReference<Json> get _slides => _user.collection('slides');
  CollectionReference<Json> get _notes => _user.collection('notes');

  /// Firestore hands back Timestamps; the JSON layer expects DateTimes.
  static Json _dates(Json j) => {
    for (final e in j.entries)
      e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };

  @override
  Stream<List<Topic>> topics() => _topics.snapshots().map(
    (q) => [for (final d in q.docs) topicFromJson(d.id, _dates(d.data()))],
  );

  @override
  Stream<List<Slide>> slides() => _slides.snapshots().map(
    (q) => [for (final d in q.docs) slideFromJson(d.id, _dates(d.data()))],
  );

  @override
  Stream<List<Note>> notes() => _notes.snapshots().map(
    (q) => [for (final d in q.docs) noteFromJson(d.id, _dates(d.data()))],
  );

  @override
  Future<void> saveTopic(Topic topic) =>
      _topics.doc(topic.id).set(topicToJson(topic));

  @override
  Future<void> deleteTopic(String topicId) async {
    final slides = await _slides.where('topicId', isEqualTo: topicId).get();
    final notes = await _notes.where('topicId', isEqualTo: topicId).get();
    // Batches hold up to 500 writes; split long topics.
    final refs = [
      for (final d in slides.docs) d.reference,
      for (final d in notes.docs) d.reference,
      _topics.doc(topicId),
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
  Future<void> saveSlides(List<Slide> slides) async {
    for (var i = 0; i < slides.length; i += 450) {
      final batch = _db.batch();
      for (final s in slides.skip(i).take(450)) {
        batch.set(_slides.doc(s.id), slideToJson(s));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteSlide(String slideId) => _slides.doc(slideId).delete();

  @override
  Future<void> saveNote(Note note) => _notes.doc(note.id).set(noteToJson(note));

  @override
  Future<void> setUpNewAccount() async {
    final profile = await _user.get();
    if (profile.exists) return;
    await _user.set({'createdAt': FieldValue.serverTimestamp()});
    final sample = MockData.sampleForNewAccount();
    await saveTopic(sample.topic);
    await saveSlides(sample.slides);
    await saveNote(sample.note);
  }
}

/// Everything in memory: tests, previews, and runs without Firebase.
class InMemoryLibraryRepository implements LibraryRepository {
  InMemoryLibraryRepository({
    List<Topic> topics = const [],
    List<Slide> slides = const [],
    List<Note> notes = const [],
  }) : _topicList = [...topics],
       _slideList = [...slides],
       _noteList = [...notes];

  /// The full sample library used before sign-in to Firebase.
  factory InMemoryLibraryRepository.sample() => InMemoryLibraryRepository(
    topics: MockData.topics,
    slides: MockData.slides(),
    notes: MockData.notes(),
  );

  final List<Topic> _topicList;
  final List<Slide> _slideList;
  final List<Note> _noteList;
  final _changed = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  void _notify() => _changed.add(null);

  @override
  Stream<List<Topic>> topics() => _watch(() => List.of(_topicList));
  @override
  Stream<List<Slide>> slides() => _watch(() => List.of(_slideList));
  @override
  Stream<List<Note>> notes() => _watch(() => List.of(_noteList));

  void _upsert<T>(List<T> list, T item, String Function(T) id) {
    final i = list.indexWhere((x) => id(x) == id(item));
    if (i < 0) {
      list.add(item);
    } else {
      list[i] = item;
    }
  }

  @override
  Future<void> saveTopic(Topic topic) async {
    _upsert(_topicList, topic, (t) => t.id);
    _notify();
  }

  @override
  Future<void> deleteTopic(String topicId) async {
    _topicList.removeWhere((t) => t.id == topicId);
    _slideList.removeWhere((s) => s.topicId == topicId);
    _noteList.removeWhere((n) => n.topicId == topicId);
    _notify();
  }

  @override
  Future<void> saveSlides(List<Slide> slides) async {
    for (final s in slides) {
      _upsert(_slideList, s, (x) => x.id);
    }
    _notify();
  }

  @override
  Future<void> deleteSlide(String slideId) async {
    _slideList.removeWhere((s) => s.id == slideId);
    _notify();
  }

  @override
  Future<void> saveNote(Note note) async {
    _upsert(_noteList, note, (n) => n.id);
    _notify();
  }

  @override
  Future<void> setUpNewAccount() async {}
}

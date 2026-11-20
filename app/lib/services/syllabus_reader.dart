import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/planner.dart';
import '../providers/library_provider.dart';

/// One page of a syllabus to read: a PDF or a photo.
class SyllabusFile {
  const SyllabusFile(this.bytes, this.mimeType);
  final Uint8List bytes;
  final String mimeType;

  bool get isPdf => mimeType == 'application/pdf';
}

/// What the reader found, for the review screen. Nothing is saved until
/// the person checks it.
class SyllabusResult {
  const SyllabusResult({
    required this.code,
    required this.name,
    this.instructor = '',
    this.section = '',
    this.meetings = const [],
    this.weights = const [],
    this.items = const [],
    this.sample = false,
  });

  final String code;
  final String name;
  final String instructor;
  final String section;
  final List<Meeting> meetings;
  final List<GradeWeight> weights;

  /// Dated items, with `topicId` empty until the course is saved.
  final List<Deadline> items;

  /// A made-up result (preview and tests have no server).
  final bool sample;
}

/// The reader said no, in words for the screen.
class SyllabusReadFailed implements Exception {
  const SyllabusReadFailed(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns readSyllabus's reply (functions/lib/syllabus.js) into planner
/// values. Times are minutes after midnight; dates are "YYYY-MM-DD" or ""
/// when the syllabus gave none.
SyllabusResult syllabusFromJson(Map<String, dynamic> j) {
  int? minutes(Object? v) => v is num ? v.toInt() : null;
  final items = <Deadline>[];
  final list = j['items'] as List? ?? const [];
  for (var i = 0; i < list.length; i++) {
    final it = (list[i] as Map).cast<String, dynamic>();
    final type = ItemType.values.firstWhere(
      (t) => t.name == it['type'] && t != ItemType.classSession,
      orElse: () => ItemType.task,
    );
    final day = DateTime.tryParse(it['date'] as String? ?? '');
    final time = minutes(it['time']);
    final end = minutes(it['endTime']);
    // No time given: things handed in are due at the end of the day; an
    // exam without a time needs checking.
    final at = time ?? 23 * 60 + 59;
    DateTime? on(int m) => day == null
        ? null
        : DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
    final page = minutes(it['page']) ?? 0;
    final timed = type == ItemType.exam || type == ItemType.quiz;
    items.add(
      Deadline(
        id: 'found-$i',
        topicId: '',
        type: type,
        title: it['title'] as String? ?? '',
        due: on(at),
        endsAt: end == null ? null : on(end),
        room: it['room'] as String? ?? '',
        weight: (it['weight'] as num?)?.toDouble(),
        needsCheck: it['unsure'] == true || (timed && time == null),
        source: page > 0 ? 'Syllabus, page $page' : 'Syllabus',
      ),
    );
  }
  items.sort((a, b) {
    if (a.due == null) return b.due == null ? 0 : 1;
    if (b.due == null) return -1;
    return a.due!.compareTo(b.due!);
  });
  return SyllabusResult(
    code: j['code'] as String? ?? '',
    name: j['name'] as String? ?? '',
    instructor: j['instructor'] as String? ?? '',
    section: j['section'] as String? ?? '',
    meetings: [
      for (final m in (j['meetings'] as List? ?? const []))
        Meeting(
          weekday: (m as Map)['weekday'] as int,
          start: m['start'] as int,
          end: m['end'] as int,
          room: m['room'] as String? ?? '',
        ),
    ],
    weights: [
      for (final w in (j['weights'] as List? ?? const []))
        GradeWeight(
          (w as Map)['label'] as String,
          (w['percent'] as num).toDouble(),
        ),
    ],
    items: items,
  );
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

abstract class SyllabusReader {
  /// Reads [files] (one PDF, or photos in page order). [term] helps turn
  /// "Week 5" into dates.
  Future<SyllabusResult> read(List<SyllabusFile> files, {Term? term});
}

/// Uploads the files to the person's syllabi folder and asks the server
/// (readSyllabus) to read them; the server deletes them afterwards.
class ServerSyllabusReader implements SyllabusReader {
  ServerSyllabusReader(this._storage, this._functions, this._uid);

  final FirebaseStorage _storage;
  final FirebaseFunctions _functions;
  final String _uid;
  static const _uuid = Uuid();

  @override
  Future<SyllabusResult> read(List<SyllabusFile> files, {Term? term}) async {
    final batch = _uuid.v4().substring(0, 8);
    final paths = <String>[];
    try {
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        final path = 'users/$_uid/syllabi/$batch-$i.${f.isPdf ? 'pdf' : 'jpg'}';
        await _storage
            .ref(path)
            .putData(f.bytes, SettableMetadata(contentType: f.mimeType));
        paths.add(path);
      }
      final result = await _functions
          .httpsCallable(
            'readSyllabus',
            options: HttpsCallableOptions(timeout: const Duration(minutes: 3)),
          )
          .call({
            'paths': paths,
            'today': _iso(DateTime.now()),
            if (term != null) ...{
              'termName': term.name,
              'termStart': _iso(term.start),
              'termEnd': _iso(term.end),
            },
          });
      return syllabusFromJson(
        Map<String, dynamic>.from(
          result.data as Map,
        ).map((k, v) => MapEntry(k, _plain(v))),
      );
    } on FirebaseFunctionsException catch (e) {
      throw SyllabusReadFailed(
        e.message ?? 'Couldn’t read that syllabus. Try again, or type it in.',
      );
    } on FirebaseException catch (_) {
      throw const SyllabusReadFailed(
        'Couldn’t upload the syllabus. Check your connection and try again.',
      );
    }
  }

  /// Callable results arrive as `Map<Object?, Object?>`; make them JSON maps.
  static Object? _plain(Object? v) => switch (v) {
    final Map m => {
      for (final e in m.entries) e.key.toString(): _plain(e.value),
    },
    final List l => [for (final x in l) _plain(x)],
    _ => v,
  };
}

/// No server in preview and tests: returns a sample after a moment.
class SampleSyllabusReader implements SyllabusReader {
  const SampleSyllabusReader();

  @override
  Future<SyllabusResult> read(List<SyllabusFile> files, {Term? term}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return sampleSyllabus();
  }
}

final syllabusReaderProvider = Provider<SyllabusReader>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null || Firebase.apps.isEmpty) {
    return const SampleSyllabusReader();
  }
  return ServerSyllabusReader(
    FirebaseStorage.instance,
    FirebaseFunctions.instance,
    user.uid,
  );
});

/// The made-up physics syllabus shown in preview.
SyllabusResult sampleSyllabus() {
  final today = dateOnly(DateTime.now());
  DateTime at(int d, int h, [int m = 0]) =>
      DateTime(today.year, today.month, today.day + d, h, m);
  Deadline d(
    String id,
    ItemType type,
    String title,
    DateTime? due, {
    double? weight,
    String room = '',
    bool check = false,
    int page = 2,
  }) => Deadline(
    id: id,
    topicId: '',
    type: type,
    title: title,
    due: due,
    weight: weight,
    room: room,
    needsCheck: check,
    source: 'Syllabus, page $page',
  );
  return SyllabusResult(
    code: 'PHY 201',
    name: 'Electricity and Magnetism',
    instructor: 'Dr. R. Okoro',
    section: '01',
    sample: true,
    meetings: const [
      Meeting(weekday: 1, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
      Meeting(weekday: 3, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
      Meeting(weekday: 5, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
    ],
    weights: const [
      GradeWeight('Homework', 20),
      GradeWeight('Labs', 20),
      GradeWeight('Midterms', 30),
      GradeWeight('Final', 30),
    ],
    items: [
      d(
        'hw9',
        ItemType.assignment,
        'Homework 9: Gauss’s law',
        at(3, 23, 59),
        weight: 2,
      ),
      d(
        'lab8',
        ItemType.assignment,
        'Lab 8: RC circuits',
        at(5, 17),
        weight: 2.5,
      ),
      d(
        'mid2',
        ItemType.exam,
        'Midterm 2',
        at(10, 11),
        weight: 15,
        room: 'PHYS 140',
        page: 3,
      ),
      d('quiz6', ItemType.quiz, 'Quiz 6: magnetic fields', null, check: true),
      d(
        'proj',
        ItemType.project,
        'Final project: motor build',
        at(20, 23, 59),
        check: true,
        page: 4,
      ),
      d(
        'final',
        ItemType.exam,
        'Final exam',
        at(28, 8),
        weight: 30,
        room: 'PHYS 110',
        page: 3,
      ),
    ],
  );
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/library_provider.dart';

enum JobStage { reading, writing, saving }

enum JobStatus { queued, running, done, failed }

/// A generation job as the server reports it (users/{uid}/jobs/{id}).
class JobProgress {
  const JobProgress({
    required this.status,
    required this.stage,
    required this.done,
    required this.total,
    this.noteId,
    this.error,
  });

  final JobStatus status;
  final JobStage stage;
  final int done;
  final int total;
  final String? noteId;
  final String? error;

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);

  factory JobProgress.fromJson(Map<String, dynamic> j) => JobProgress(
    status: _enum(JobStatus.values, j['status'], JobStatus.queued),
    stage: _enum(JobStage.values, j['stage'], JobStage.reading),
    done: (j['done'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    noteId: j['noteId'] as String?,
    error: j['error'] as String?,
  );
}

/// Why the server wouldn't start a note, in words for the screen.
class GenerationRefused implements Exception {
  const GenerationRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Makes notes on the server (functions/index.js). The work carries on if
/// the app is closed; the note shows up in the library when it's done.
class GenerationService {
  GenerationService(this._functions, this._db, this._uid);

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;
  final String _uid;

  /// Starts a note from [slideIds] (all uploaded) and returns the job id.
  Future<String> start(String topicId, List<String> slideIds) async {
    try {
      final result = await _functions.httpsCallable('startGeneration').call({
        'topicId': topicId,
        'slideIds': slideIds,
      });
      return (result.data as Map)['jobId'] as String;
    } on FirebaseFunctionsException catch (e) {
      throw GenerationRefused(e.message ?? 'The note couldn’t be started.');
    }
  }

  Stream<JobProgress> watch(String jobId) => _db
      .collection('users')
      .doc(_uid)
      .collection('jobs')
      .doc(jobId)
      .snapshots()
      .where((s) => s.exists)
      .map((s) => JobProgress.fromJson(s.data()!));
}

/// Null in preview and tests (no Firebase) and when signed out; the
/// generating screen then makes a sample note on the phone instead.
final generationServiceProvider = Provider<GenerationService?>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null || Firebase.apps.isEmpty) return null;
  return GenerationService(
    FirebaseFunctions.instance,
    FirebaseFirestore.instance,
    user.uid,
  );
});

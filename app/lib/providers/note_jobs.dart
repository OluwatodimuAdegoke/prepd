import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/generation_service.dart';
import '../services/reminders.dart';
import 'library_provider.dart';

/// One note being made for a topic.
class NoteJob {
  const NoteJob({
    required this.topicId,
    required this.slideIds,
    required this.onServer,
    this.uploaded = 0,
    this.job,
    this.sample = 0,
    this.noteId,
    this.failed,
  });

  final String topicId;
  final List<String> slideIds;

  /// False in preview, or for sample slides with no photo: the note is
  /// made on the phone after a short pretend wait.
  final bool onServer;

  /// Slides uploaded so far (server only).
  final int uploaded;

  /// What the server reports once the job has started.
  final JobProgress? job;

  /// 0–1 of the pretend wait (phone only).
  final double sample;

  /// Set when the note is ready.
  final String? noteId;

  /// Why it failed, when it did.
  final String? failed;

  bool get running => noteId == null && failed == null;

  NoteJob copyWith({
    int? uploaded,
    JobProgress? job,
    double? sample,
    String? noteId,
    String? failed,
  }) => NoteJob(
    topicId: topicId,
    slideIds: slideIds,
    onServer: onServer,
    uploaded: uploaded ?? this.uploaded,
    job: job ?? this.job,
    sample: sample ?? this.sample,
    noteId: noteId ?? this.noteId,
    failed: failed ?? this.failed,
  );
}

/// Makes notes in the background, one job per topic, so leaving the
/// generating screen doesn't stop anything. While that screen is open it
/// takes the person to the result; once it's closed, a notification does.
///
/// This lives as long as the app does. If the phone closes the app, a job
/// already on the server still finishes and the note syncs in next time,
/// but nothing is shown when it's done.
class NoteJobs extends Notifier<Map<String, NoteJob>> {
  /// How many generating screens are open per topic (a count, as a new
  /// one can open before the old one has finished closing).
  final _watching = <String, int>{};
  final _cleanup = <String, void Function()>{};

  @override
  Map<String, NoteJob> build() {
    ref.onDispose(() {
      for (final stop in _cleanup.values) {
        stop();
      }
    });
    return const {};
  }

  /// The generating screen opened or closed for [topicId].
  void watch(String topicId) =>
      _watching[topicId] = (_watching[topicId] ?? 0) + 1;
  void unwatch(String topicId) {
    final n = (_watching[topicId] ?? 1) - 1;
    n > 0 ? _watching[topicId] = n : _watching.remove(topicId);
  }

  bool _seen(String topicId) => _watching.containsKey(topicId);

  /// Starts making a note from the topic's waiting slides ([only] those,
  /// when given). Does nothing if one is already being made.
  void start(String topicId, {Set<String>? only}) {
    if (state[topicId]?.running ?? false) return;
    final waiting = ref
        .read(libraryProvider)
        .waitingFor(topicId)
        .where((s) => only == null || only.contains(s.id));
    final photos = [
      for (final s in waiting)
        if (s.hash != null) s.id,
    ];
    final server = photos.isEmpty ? null : ref.read(generationServiceProvider);
    final job = NoteJob(
      topicId: topicId,
      slideIds: server == null ? [for (final s in waiting) s.id] : photos,
      onServer: server != null,
    );
    _set(job);
    if (server == null) {
      _runOnPhone(topicId, only);
    } else {
      _runOnServer(topicId, server);
    }
  }

  /// The screen has shown the result; forget the job.
  void clear(String topicId) {
    _stop(topicId);
    state = {...state}..remove(topicId);
  }

  // ---- Phone (preview and sample slides) --------------------------------

  void _runOnPhone(String topicId, Set<String>? only) {
    final timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      final job = state[topicId];
      if (job == null || !job.running) return;
      final p = job.sample + 0.01;
      if (ref.read(settingsProvider).simulateFailure && p >= 0.55) {
        _fail(topicId, 'Something went wrong on our side.');
      } else if (p >= 1) {
        final note = ref
            .read(libraryProvider.notifier)
            .generate(topicId, only: only);
        _finish(topicId, note.id);
      } else {
        _set(job.copyWith(sample: p));
      }
    });
    _cleanup[topicId] = timer.cancel;
  }

  // ---- Server ------------------------------------------------------------

  void _runOnServer(String topicId, GenerationService server) {
    var started = false;
    StreamSubscription<JobProgress>? jobSub;
    late final ProviderSubscription<LibraryState> libSub;

    void onLibrary(LibraryState lib) {
      final job = state[topicId];
      if (job == null || !job.running) return;
      final noteId = job.job?.noteId;
      if (noteId != null) {
        // The note arrives through the library's own sync; done then.
        if (lib.note(noteId) != null) _finish(topicId, noteId);
        return;
      }
      if (started) return;
      final uploaded = lib.slides
          .where((s) => job.slideIds.contains(s.id) && s.storagePath != null)
          .length;
      if (uploaded != job.uploaded) _set(job.copyWith(uploaded: uploaded));
      if (uploaded < job.slideIds.length) return;
      started = true;
      server
          .start(topicId, job.slideIds)
          .then((jobId) {
            if (!(state[topicId]?.running ?? false)) return;
            jobSub = server.watch(jobId).listen((p) {
              final cur = state[topicId];
              if (cur == null || !cur.running) return;
              _set(cur.copyWith(job: p));
              if (p.status == JobStatus.failed) {
                _fail(topicId, p.error ?? 'Something went wrong on our side.');
              } else if (p.status == JobStatus.done) {
                onLibrary(ref.read(libraryProvider));
              }
            }, onError: (Object e) => _fail(topicId, e.toString()));
          })
          .catchError((Object e) {
            _fail(topicId, e.toString());
          });
    }

    libSub = ref.listen(libraryProvider, (_, lib) => onLibrary(lib));
    _cleanup[topicId] = () {
      libSub.close();
      jobSub?.cancel();
    };
    onLibrary(ref.read(libraryProvider));
  }

  // ---- Endings -----------------------------------------------------------

  void _finish(String topicId, String noteId) {
    final job = state[topicId];
    if (job == null || !job.running) return;
    _stop(topicId);
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(notesLeft: (s.notesLeft - 1).clamp(0, 99)));
    if (_seen(topicId)) {
      _set(job.copyWith(noteId: noteId));
      return;
    }
    // Nobody's looking: say so, and let the tap open it.
    state = {...state}..remove(topicId);
    final code = ref.read(libraryProvider).topic(topicId)?.code;
    ref
        .read(remindersProvider)
        .showNow(
          'Your note is ready',
          [?code, '${job.slideIds.length} slides', 'tap to open'].join(' · '),
          route: '/keep/$noteId',
          id: _notificationId,
        );
  }

  void _fail(String topicId, String reason) {
    final job = state[topicId];
    if (job == null || !job.running) return;
    _stop(topicId);
    if (_seen(topicId)) {
      _set(job.copyWith(failed: reason));
      return;
    }
    state = {...state}..remove(topicId);
    final code = ref.read(libraryProvider).topic(topicId)?.code;
    ref
        .read(remindersProvider)
        .showNow(
          'Your note couldn’t be made',
          [?code, 'your slides are safe, tap to try again'].join(' · '),
          route: '/failed/$topicId?reason=${Uri.encodeQueryComponent(reason)}',
          id: _notificationId,
        );
  }

  static const _notificationId = 900002;

  void _set(NoteJob job) => state = {...state, job.topicId: job};

  void _stop(String topicId) => _cleanup.remove(topicId)?.call();
}

final noteJobsProvider = NotifierProvider<NoteJobs, Map<String, NoteJob>>(
  NoteJobs.new,
);

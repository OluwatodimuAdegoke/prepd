import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/library_provider.dart';
import 'slide_files.dart';

/// Sends saved slides up to Cloud Storage, two at a time, as soon as they
/// exist. Failures (no signal, app closed) are retried the next time the
/// library changes or the app starts; nothing is lost because the file
/// stays on the phone until the slide is deleted.
class UploadQueue {
  UploadQueue(this._ref, this._storage, this._uid);

  final Ref _ref;
  final FirebaseStorage _storage;
  final String _uid;
  final _active = <String>{};

  /// Slides whose last try failed, and when; they wait before retrying so
  /// an offline phone doesn't retry in a tight loop.
  final _failedAt = <String, DateTime>{};
  Timer? _retry;
  static const _backoff = Duration(seconds: 30);
  static const _parallel = 2;

  void pump() {
    final waiting = _ref
        .read(libraryProvider)
        .slides
        .where(
          (s) =>
              s.needsUpload && !_active.contains(s.id) && !_coolingDown(s.id),
        )
        .toList();
    for (final slide in waiting) {
      if (_active.length >= _parallel) return;
      unawaited(_upload(slide));
    }
  }

  bool _coolingDown(String id) {
    final at = _failedAt[id];
    return at != null && DateTime.now().difference(at) < _backoff;
  }

  Future<void> _upload(Slide slide) async {
    final file = _ref.read(slideFilesProvider).fileFor(slide.id);
    if (file == null) return; // Taken on another phone; that one uploads it.
    _active.add(slide.id);
    final path = 'users/$_uid/slides/${slide.id}.jpg';
    try {
      await _storage
          .ref(path)
          .putFile(
            file,
            SettableMetadata(
              contentType: 'image/jpeg',
              customMetadata: {'hash': slide.hash ?? ''},
            ),
          );
      _failedAt.remove(slide.id);
      if (_ref.mounted) {
        _ref.read(libraryProvider.notifier).markUploaded(slide.id, path);
      }
    } catch (e) {
      debugPrint('Upload of ${slide.id} failed, will retry: $e');
      _failedAt[slide.id] = DateTime.now();
      _retry ??= Timer(_backoff, () {
        _retry = null;
        if (_ref.mounted) pump();
      });
    } finally {
      _active.remove(slide.id);
      if (_ref.mounted) pump();
    }
  }

  Future<void> deleteRemote(String storagePath) async {
    try {
      await _storage.ref(storagePath).delete();
    } catch (_) {
      // Already gone, or offline: the server's cleanup removes strays.
    }
  }
}

/// Null when signed out or without Firebase (tests, previews).
final uploadQueueProvider = Provider<UploadQueue?>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null || kIsWeb || Firebase.apps.isEmpty) return null;
  final queue = UploadQueue(ref, FirebaseStorage.instance, user.uid);
  ref.listen(libraryProvider, (_, _) => queue.pump(), fireImmediately: true);
  return queue;
});

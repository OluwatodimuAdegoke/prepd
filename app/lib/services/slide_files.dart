import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// A slide image saved on the phone.
class SavedImage {
  const SavedImage({required this.hash, required this.bytes});
  final String hash;
  final int bytes;
}

/// Slide images on the phone, one file per slide id. Every shot is written
/// here before anything else happens, so a crash or a dead network never
/// loses it.
abstract class SlideFiles {
  /// Shrinks [sourcePath] to the 1600 px copy, saves it for [slideId] and
  /// returns its hash and size.
  Future<SavedImage> save(String sourcePath, String slideId);

  /// The saved file for a slide, if this phone has it.
  File? fileFor(String slideId);

  Future<void> delete(String slideId);
}

class DeviceSlideFiles implements SlideFiles {
  Directory? _dir;

  /// Call once at start-up so [fileFor] can answer synchronously.
  Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    _dir = await Directory('${docs.path}/slides').create(recursive: true);
  }

  String _path(String id) => '${_dir!.path}/$id.jpg';

  @override
  Future<SavedImage> save(String sourcePath, String slideId) async {
    if (_dir == null) await init();
    final target = _path(slideId);
    // 1600 px on the long side is plenty to read a slide; about 200 KB.
    final out = await FlutterImageCompress.compressAndGetFile(
      sourcePath,
      target,
      minWidth: 1600,
      minHeight: 1200,
      quality: 85,
    );
    final file = File(out?.path ?? target);
    if (!file.existsSync()) {
      // Compression failed: keep the original rather than lose the shot.
      await File(sourcePath).copy(target);
    }
    final data = await File(target).readAsBytes();
    return SavedImage(
      hash: sha256.convert(data).toString(),
      bytes: data.length,
    );
  }

  @override
  File? fileFor(String slideId) {
    if (_dir == null) return null;
    final f = File(_path(slideId));
    return f.existsSync() ? f : null;
  }

  @override
  Future<void> delete(String slideId) async {
    final f = fileFor(slideId);
    if (f != null) await f.delete();
  }
}

/// Tests and previews: nothing touches the disk.
class MemorySlideFiles implements SlideFiles {
  final saved = <String, String>{};

  @override
  Future<SavedImage> save(String sourcePath, String slideId) async {
    saved[slideId] = sourcePath;
    return SavedImage(
      hash: sha256.convert(sourcePath.codeUnits).toString(),
      bytes: 200000,
    );
  }

  @override
  File? fileFor(String slideId) => null;

  @override
  Future<void> delete(String slideId) async => saved.remove(slideId);
}

/// Overridden in main() with an initialised [DeviceSlideFiles].
final slideFilesProvider = Provider<SlideFiles>(
  (ref) =>
      Firebase.apps.isEmpty || kIsWeb ? MemorySlideFiles() : DeviceSlideFiles(),
);

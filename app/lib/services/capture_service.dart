import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// A capture problem worded for people.
class CaptureFailure implements Exception {
  const CaptureFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Where slide photos come from. Paths returned are temporary files the
/// caller must copy (SlideFiles does) before they're cleaned up.
abstract class CaptureService {
  /// True when a real document scanner is available (Android and iOS).
  bool get canScan;

  /// Opens the scanner: finds the slide edges, crops and straightens each
  /// shot. Null if the person backs out.
  Future<List<String>?> scan();

  /// Lets the person pick slide photos from their gallery.
  Future<List<String>> pickFromGallery();
}

/// ML Kit's document scanner on Android, Apple's document camera on iOS.
/// Neither saves to the gallery, so the camera roll stays clean.
class DeviceCaptureService implements CaptureService {
  final _picker = ImagePicker();

  @override
  bool get canScan => !kIsWeb;

  @override
  Future<List<String>?> scan() async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: 100,
        scannerSource: ScannerSource.camera,
        output: ScanOutput.images,
      );
      return result?.images;
    } on CunningDocumentScannerException catch (e) {
      throw CaptureFailure(
        e.code == 'permission_denied'
            ? 'Camera access is off. Turn it on in Settings to snap slides.'
            : 'The camera couldn’t start. Try again.',
      );
    }
  }

  @override
  Future<List<String>> pickFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 95);
    return [for (final f in files) f.path];
  }
}

/// Tests and previews: no real camera. Snap mode shows its simulated
/// viewfinder instead.
class PreviewCaptureService implements CaptureService {
  @override
  bool get canScan => false;

  @override
  Future<List<String>?> scan() async => null;

  @override
  Future<List<String>> pickFromGallery() async => const [];
}

final captureServiceProvider = Provider<CaptureService>(
  (ref) =>
      Firebase.apps.isEmpty ? PreviewCaptureService() : DeviceCaptureService(),
);

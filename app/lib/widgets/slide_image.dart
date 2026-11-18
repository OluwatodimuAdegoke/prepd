import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/slide_files.dart';
import '../theme/app_colors.dart';
import 'common.dart';

/// Download link for an uploaded slide; cached for the session.
final slideUrlProvider = FutureProvider.family<String, String>(
  (ref, path) => FirebaseStorage.instance.ref(path).getDownloadURL(),
);

/// A slide as a 4:3 picture: the phone's own copy if it has one, else the
/// uploaded copy, else the drawn stand-in (sample data, or still uploading
/// from another phone).
class SlideImage extends ConsumerWidget {
  const SlideImage({
    super.key,
    required this.slide,
    this.showNumber = true,
    this.highlight,
  });

  final Slide slide;
  final bool showNumber;

  /// Region to outline, as fractions (left, top, right, bottom).
  final List<double>? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(slideFilesProvider).fileFor(slide.id);
    final remote = file == null && slide.storagePath != null
        ? ref.watch(slideUrlProvider(slide.storagePath!)).value
        : null;

    if (file == null && remote == null) {
      return SlideThumb(
        kind: slide.kind,
        number: showNumber ? slide.number : null,
        highlight: highlight,
      );
    }

    return Semantics(
      image: true,
      label: 'Slide ${slide.number}',
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: AppColors.paper),
                if (file != null)
                  Image.file(file, fit: BoxFit.cover, cacheWidth: 800)
                else
                  Image.network(remote!, fit: BoxFit.cover, cacheWidth: 800),
                if (highlight case final h?)
                  Positioned(
                    left: h[0] * box.maxWidth,
                    top: h[1] * box.maxHeight,
                    width: (h[2] - h[0]) * box.maxWidth,
                    height: (h[3] - h[1]) * box.maxHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.accent, width: 3),
                        borderRadius: BorderRadius.circular(6),
                        color: AppColors.accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                if (showNumber)
                  Positioned(
                    right: 6,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${slide.number}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (slide.needsUpload)
                  const Positioned(
                    left: 6,
                    top: 6,
                    child: Tooltip(
                      message: 'Uploading',
                      child: Icon(
                        Icons.cloud_upload_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

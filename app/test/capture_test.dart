import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/models/models.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/services/slide_files.dart';

/// Without Firebase the app uses the in-memory library and [MemorySlideFiles],
/// so capture can be tested without a camera or disk.
void main() {
  late ProviderContainer container;

  setUp(() async {
    container = ProviderContainer();
    container.read(libraryProvider);
    await Future<void>.delayed(Duration.zero); // let the sample library load
  });

  tearDown(() => container.dispose());

  test('captured photos are saved, numbered and queued for upload', () async {
    final lib = container.read(libraryProvider.notifier);
    final before = container.read(libraryProvider).slidesFor('t-ds').length;
    final result = await lib.addCapturedSlides('t-ds', [
      '/tmp/a.jpg',
      '/tmp/b.jpg',
    ]);

    expect(result.added, hasLength(2));
    expect(result.duplicates, 0);
    final slides = container.read(libraryProvider).slidesFor('t-ds');
    expect(slides, hasLength(before + 2));
    expect(slides.first.number, before + 2);
    expect(result.added.every((s) => s.needsUpload && s.waiting), isTrue);
    final files = container.read(slideFilesProvider) as MemorySlideFiles;
    expect(files.saved.keys, containsAll(result.added.map((s) => s.id)));
  });

  test('the same photo twice is skipped as a duplicate', () async {
    final lib = container.read(libraryProvider.notifier);
    await lib.addCapturedSlides('t-ds', ['/tmp/a.jpg']);
    final again = await lib.addCapturedSlides('t-ds', [
      '/tmp/a.jpg',
      '/tmp/c.jpg',
      '/tmp/c.jpg',
    ]);
    expect(again.added, hasLength(1));
    expect(again.duplicates, 2);
  });

  test('uploading marks the slide and deleting removes its file', () async {
    final lib = container.read(libraryProvider.notifier);
    final added = (await lib.addCapturedSlides('t-ds', [
      '/tmp/x.jpg',
    ])).added.single;
    lib.markUploaded(added.id, 'users/u/slides/${added.id}.jpg');
    final uploaded = container
        .read(libraryProvider)
        .slides
        .firstWhere((s) => s.id == added.id);
    expect(uploaded.needsUpload, isFalse);
    expect(uploaded.storagePath, 'users/u/slides/${added.id}.jpg');

    lib.deleteSlide(added.id);
    await Future<void>.delayed(Duration.zero);
    final files = container.read(slideFilesProvider) as MemorySlideFiles;
    expect(files.saved.containsKey(added.id), isFalse);
    expect(
      container.read(libraryProvider).slides.any((s) => s.id == added.id),
      isFalse,
    );
  });

  test(
    'snapping into Unsorted creates it, and slides can be moved out',
    () async {
      final lib = container.read(libraryProvider.notifier);
      expect(container.read(libraryProvider).topic(Topic.inboxId), isNull);
      final shots = (await lib.addCapturedSlides(Topic.inboxId, [
        '/tmp/u1.jpg',
        '/tmp/u2.jpg',
      ])).added;
      expect(
        container.read(libraryProvider).topic(Topic.inboxId)?.code,
        'Unsorted',
      );

      final before = container.read(libraryProvider).slidesFor('t-ds');
      final moved = lib.moveSlides({shots.first.id}, 't-ds');
      expect(moved, 1);
      final state = container.read(libraryProvider);
      expect(state.waitingFor(Topic.inboxId).map((s) => s.id), [shots.last.id]);
      final arrived = state.slides.firstWhere((s) => s.id == shots.first.id);
      expect(arrived.topicId, 't-ds');
      expect(arrived.number, before.first.number + 1);
    },
  );

  test('generating from selected slides leaves the rest waiting', () {
    final lib = container.read(libraryProvider.notifier);
    final waiting = container.read(libraryProvider).waitingFor('t-os');
    expect(waiting, hasLength(18));
    final pick = {waiting[0].id, waiting[1].id};
    final note = lib.generate('t-os', only: pick);
    final after = container.read(libraryProvider);
    expect(after.waitingFor('t-os'), hasLength(16));
    expect(
      after.slides.where((s) => s.noteId == note.id).map((s) => s.id).toSet(),
      pick,
    );
  });
}

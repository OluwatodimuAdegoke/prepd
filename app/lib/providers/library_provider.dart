import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/library_repository.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import 'edit_history.dart';
import '../services/slide_files.dart';
import '../services/upload_queue.dart';
import '../services/prefs.dart';
import '../theme/app_colors.dart';

/// Everything you've captured and generated, kept in step with the
/// library repository (Firestore when signed in).
class LibraryState {
  const LibraryState({
    required this.topics,
    required this.slides,
    required this.notes,
    this.lastTopicId,
  });

  final List<Topic> topics;
  final List<Slide> slides;
  final List<Note> notes;

  /// Where Snap from Home goes.
  final String? lastTopicId;

  Topic? topic(String id) {
    for (final t in topics) {
      if (t.id == id) return t;
    }
    return null;
  }

  Note? note(String id) {
    for (final n in notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  List<Slide> slidesFor(String topicId) =>
      slides.where((s) => s.topicId == topicId).toList()
        ..sort((a, b) => b.number.compareTo(a.number));

  List<Slide> waitingFor(String topicId) =>
      slidesFor(topicId).where((s) => s.waiting).toList();

  List<Note> notesFor(String topicId) =>
      notes.where((n) => n.topicId == topicId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<Note> get recentNotes =>
      [...notes]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  int get totalWaiting => slides.where((s) => s.waiting).length;

  List<Flashcard> get dueCards => [
    for (final n in notes) ...n.cards.where((c) => c.due),
  ];

  Map<String, int> get tagCounts {
    final counts = <String, int>{};
    for (final n in notes) {
      for (final t in n.tags) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    return counts;
  }

  LibraryState copyWith({
    List<Topic>? topics,
    List<Slide>? slides,
    List<Note>? notes,
    String? lastTopicId,
  }) => LibraryState(
    topics: topics ?? this.topics,
    slides: slides ?? this.slides,
    notes: notes ?? this.notes,
    lastTopicId: lastTopicId ?? this.lastTopicId,
  );
}

class LibraryNotifier extends Notifier<LibraryState> {
  late LibraryRepository _repo;

  @override
  LibraryState build() {
    _repo = ref.watch(libraryRepositoryProvider);
    final subs = [
      _repo.topics().listen(
        (t) => state = state.copyWith(
          topics: t,
          lastTopicId: state.lastTopicId ?? (t.isEmpty ? null : t.first.id),
        ),
      ),
      _repo.slides().listen((s) => state = state.copyWith(slides: s)),
      _repo.notes().listen(
        (n) => state = state.copyWith(
          notes: [for (final x in n) withoutCharts(x)],
        ),
      ),
    ];
    ref.onDispose(() {
      for (final s in subs) {
        s.cancel();
      }
    });
    unawaited(_repo.setUpNewAccount());
    return const LibraryState(topics: [], slides: [], notes: []);
  }

  int _counter = 0;
  String _id(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  Topic addTopic(String code, String name, Color color) {
    final topic = Topic(id: _id('t'), code: code, name: name, color: color);
    state = state.copyWith(
      topics: [...state.topics, topic],
      lastTopicId: topic.id,
    );
    unawaited(_repo.saveTopic(topic));
    return topic;
  }

  /// Saves a changed code, name or colour.
  void updateTopic(Topic topic) {
    state = state.copyWith(
      topics: [for (final t in state.topics) t.id == topic.id ? topic : t],
    );
    unawaited(_repo.saveTopic(topic));
  }

  void deleteTopic(String id) {
    state = LibraryState(
      topics: state.topics.where((t) => t.id != id).toList(),
      slides: state.slides.where((s) => s.topicId != id).toList(),
      notes: state.notes.where((n) => n.topicId != id).toList(),
      lastTopicId: state.lastTopicId == id ? null : state.lastTopicId,
    );
    unawaited(_repo.deleteTopic(id));
  }

  /// Creates the Unsorted topic the first time something goes into it.
  void _ensureTopic(String topicId) {
    if (topicId != Topic.inboxId || state.topic(topicId) != null) return;
    const inbox = Topic(
      id: Topic.inboxId,
      code: 'Unsorted',
      name: 'Slides waiting for a topic',
      color: Color(0xFF9DB2C8),
    );
    state = state.copyWith(topics: [inbox, ...state.topics]);
    unawaited(_repo.saveTopic(inbox));
  }

  /// Moves slides to another topic, numbered after the slides already there.
  /// Slides already in a note stay where they are.
  int moveSlides(Set<String> slideIds, String toTopicId) {
    _ensureTopic(toTopicId);
    final existing = state.slidesFor(toTopicId);
    var next = existing.isEmpty ? 1 : existing.first.number + 1;
    final moving =
        state.slides.where((s) => slideIds.contains(s.id) && s.waiting).toList()
          ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    final moved = {
      for (final s in moving)
        s.id: s.copyWith(topicId: toTopicId, number: next++),
    };
    state = state.copyWith(
      slides: [for (final s in state.slides) moved[s.id] ?? s],
      lastTopicId: toTopicId,
    );
    unawaited(_repo.saveSlides(moved.values.toList()));
    return moved.length;
  }

  /// One shot from Snap mode. Saved before anything else happens.
  Slide addSlide(String topicId, {bool fromGallery = false}) {
    _ensureTopic(topicId);
    final existing = state.slidesFor(topicId);
    final next = existing.isEmpty ? 1 : existing.first.number + 1;
    const kinds = SlideKind.values;
    final slide = Slide(
      id: _id('s'),
      topicId: topicId,
      number: next,
      kind: kinds[next % kinds.length],
      capturedAt: DateTime.now(),
      fromGallery: fromGallery,
    );
    state = state.copyWith(
      slides: [...state.slides, slide],
      lastTopicId: topicId,
    );
    unawaited(_repo.saveSlides([slide]));
    return slide;
  }

  void deleteSlide(String slideId) {
    final slide = state.slides.where((s) => s.id == slideId).firstOrNull;
    state = state.copyWith(
      slides: state.slides.where((s) => s.id != slideId).toList(),
    );
    unawaited(_repo.deleteSlide(slideId));
    unawaited(ref.read(slideFilesProvider).delete(slideId));
    if (slide?.storagePath case final path?) {
      unawaited(ref.read(uploadQueueProvider)?.deleteRemote(path));
    }
  }

  /// Real photos from the scanner or gallery: each is shrunk and saved on
  /// the phone first, then added to the topic (and queued for upload).
  /// Exact duplicates of a slide already in the topic are skipped.
  /// Returns the slides added and how many duplicates were skipped.
  Future<({List<Slide> added, int duplicates})> addCapturedSlides(
    String topicId,
    List<String> paths, {
    bool fromGallery = false,
  }) async {
    _ensureTopic(topicId);
    final files = ref.read(slideFilesProvider);
    final added = <Slide>[];
    var duplicates = 0;
    for (final path in paths) {
      final id = _id('s');
      final saved = await files.save(path, id);
      final known = state.slidesFor(topicId).any((s) => s.hash == saved.hash);
      if (known || added.any((s) => s.hash == saved.hash)) {
        duplicates++;
        await files.delete(id);
        continue;
      }
      final existing = state.slidesFor(topicId);
      final slide = Slide(
        id: id,
        topicId: topicId,
        number: existing.isEmpty ? 1 : existing.first.number + 1,
        kind: SlideKind.text,
        capturedAt: DateTime.now(),
        fromGallery: fromGallery,
        hash: saved.hash,
        bytes: saved.bytes,
      );
      added.add(slide);
      state = state.copyWith(
        slides: [...state.slides, slide],
        lastTopicId: topicId,
      );
    }
    if (added.isNotEmpty) await _repo.saveSlides(added);
    return (added: added, duplicates: duplicates);
  }

  /// Called by the upload queue once the image is in Cloud Storage.
  void markUploaded(String slideId, String storagePath) {
    Slide? changed;
    state = state.copyWith(
      slides: [
        for (final s in state.slides)
          if (s.id == slideId)
            changed = s.copyWith(storagePath: storagePath)
          else
            s,
      ],
    );
    if (changed != null) unawaited(_repo.saveSlides([changed]));
  }

  /// Turns the topic's waiting slides into a note. Still a sample note until
  /// the generation function (B4) exists.
  ///
  /// [only] limits it to the slides you selected; the rest keep waiting.
  Note generate(String topicId, {Set<String>? only}) {
    final waiting = [
      for (final s in state.waitingFor(topicId))
        if (only == null || only.contains(s.id)) s,
    ];
    final id = _id('n');
    final topic = state.topic(topicId)!;
    final note = withoutCharts(
      topicId == 't-os'
          ? MockData.pageReplacement(id, slideCount: waiting.length)
          : MockData.generic(id, topic, waiting.length),
    );
    final used = [for (final s in waiting) s.copyWith(noteId: id)];
    final usedIds = {for (final s in used) s.id};
    state = state.copyWith(
      notes: [...state.notes, note],
      slides: [
        for (final s in state.slides)
          if (usedIds.contains(s.id))
            used.firstWhere((u) => u.id == s.id)
          else
            s,
      ],
    );
    unawaited(_repo.saveNote(note));
    unawaited(_repo.saveSlides(used));
    return note;
  }

  void setKeep(String noteId, KeepChoice keep) =>
      _updateNote(noteId, (n) => n.copyWith(keep: keep));

  void toggleSection(String noteId, int index) => _updateNote(noteId, (n) {
    final sections = [...n.sections];
    sections[index] = sections[index].copyWith(
      expanded: !sections[index].expanded,
    );
    return n.copyWith(sections: sections);
  });

  // ---- Editing (each records an undo step) ----------------------------

  /// Applies an edit and remembers the version before it for Undo.
  /// [record] false folds the change into the previous undo step (used
  /// when typing into a block that was just added).
  void _edit(String noteId, Note Function(Note) change, {bool record = true}) {
    final before = state.note(noteId);
    if (before == null) return;
    final after = change(before);
    if (identical(after, before)) return;
    if (record) ref.read(editHistoryProvider.notifier).record(before);
    _updateNote(noteId, (_) => after);
  }

  void replaceBlock(String noteId, Block block, {bool record = true}) => _edit(
    noteId,
    record: record,
    (n) {
      return n.copyWith(
        sections: [
          for (final s in n.sections)
            s.copyWith(
              blocks: [for (final b in s.blocks) b.id == block.id ? block : b],
            ),
        ],
      );
    },
  );

  void addTag(String noteId, String tag) => _edit(
    noteId,
    (n) => n.tags.contains(tag) ? n : n.copyWith(tags: [...n.tags, tag]),
  );

  /// Puts [block] after [afterId], or at the end of section [section]
  /// (the first section when neither is given). Opens that section.
  void insertBlock(
    String noteId,
    Block block, {
    String? afterId,
    int? section,
  }) => _edit(noteId, (n) {
    final sections = [...n.sections];
    if (sections.isEmpty) {
      return n.copyWith(
        sections: [
          NoteSection(title: 'Notes', blocks: [block], expanded: true),
        ],
      );
    }
    for (var i = 0; i < sections.length; i++) {
      final blocks = [...sections[i].blocks];
      final at = afterId == null
          ? -1
          : blocks.indexWhere((b) => b.id == afterId);
      if (at >= 0) {
        blocks.insert(at + 1, block);
        sections[i] = sections[i].copyWith(blocks: blocks, expanded: true);
        return n.copyWith(sections: sections);
      }
    }
    final i = (section ?? 0).clamp(0, sections.length - 1);
    sections[i] = sections[i].copyWith(
      blocks: [...sections[i].blocks, block],
      expanded: true,
    );
    return n.copyWith(sections: sections);
  });

  void deleteBlock(String noteId, String blockId, {bool record = true}) =>
      _edit(noteId, record: record, (n) {
        return n.copyWith(
          sections: [
            for (final s in n.sections)
              s.copyWith(
                blocks: [
                  for (final b in s.blocks)
                    if (b.id != blockId) b,
                ],
              ),
          ],
        );
      });

  /// Moves a block one place up ([delta] = -1) or down (1). At the edge of
  /// a section it crosses into the next one.
  void moveBlock(String noteId, String blockId, int delta) =>
      _edit(noteId, (n) {
        final sections = [
          for (final s in n.sections) [...s.blocks],
        ];
        for (var si = 0; si < sections.length; si++) {
          final bi = sections[si].indexWhere((b) => b.id == blockId);
          if (bi < 0) continue;
          final target = bi + delta;
          final block = sections[si].removeAt(bi);
          if (target >= 0 && target <= sections[si].length) {
            sections[si].insert(target, block);
          } else if (delta < 0 && si > 0) {
            sections[si - 1].add(block);
          } else if (delta > 0 && si < sections.length - 1) {
            sections[si + 1].insert(0, block);
          } else {
            return n; // already at the very top or bottom
          }
          return n.copyWith(
            sections: [
              for (final (i, s) in n.sections.indexed)
                s.copyWith(
                  blocks: sections[i],
                  expanded: s.expanded || sections[i].contains(block),
                ),
            ],
          );
        }
        return n;
      });

  /// A blank note you write yourself, in [topicId].
  Note newNote(String topicId, {String title = 'Untitled note'}) {
    final id = _id('n');
    final note = Note(
      id: id,
      topicId: topicId,
      title: title,
      createdAt: DateTime.now(),
      slideCount: 0,
      keyPoints: const [],
      sections: [
        NoteSection(
          title: 'Notes',
          expanded: true,
          blocks: [ParagraphBlock(id: '$id-p1', text: '', edited: true)],
        ),
      ],
      keep: KeepChoice.noteOnly,
    );
    state = state.copyWith(notes: [...state.notes, note]);
    unawaited(_repo.saveNote(note));
    return note;
  }

  void renameNote(String noteId, String title) => _edit(noteId, (n) {
    final t = title.trim();
    return t.isEmpty || t == n.title ? n : n.copyWith(title: t);
  });

  void renameSection(String noteId, int index, String title) => _edit(noteId, (
    n,
  ) {
    final sections = [...n.sections];
    if (index < 0 || index >= sections.length || title.trim().isEmpty) return n;
    sections[index] = sections[index].copyWith(title: title.trim());
    return n.copyWith(sections: sections);
  });

  void undo(String noteId) {
    final current = state.note(noteId);
    final previous = current == null
        ? null
        : ref.read(editHistoryProvider.notifier).undo(current);
    if (previous != null) _updateNote(noteId, (_) => previous);
  }

  void redo(String noteId) {
    final current = state.note(noteId);
    final next = current == null
        ? null
        : ref.read(editHistoryProvider.notifier).redo(current);
    if (next != null) _updateNote(noteId, (_) => next);
  }

  /// Spaced repetition, simplified: anything but Again leaves today's queue.
  void reviewCard(String cardId, {required bool again}) {
    if (again) return;
    for (final n in state.notes) {
      if (n.cards.any((c) => c.id == cardId)) {
        _updateNote(
          n.id,
          (x) => x.copyWith(
            cards: [
              for (final c in x.cards)
                c.id == cardId ? c.copyWith(due: false) : c,
            ],
          ),
        );
      }
    }
  }

  void _updateNote(String id, Note Function(Note) change) {
    Note? changed;
    state = state.copyWith(
      notes: [
        for (final n in state.notes)
          if (n.id == id) changed = change(n) else n,
      ],
    );
    if (changed != null) unawaited(_repo.saveNote(changed));
  }
}

/// The signed-in person, or null.
final currentUserProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authServiceProvider).userChanges(),
);

/// Firestore for a signed-in account; the in-memory sample library when
/// Firebase isn't running (tests, previews).
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  if (Firebase.apps.isEmpty) return InMemoryLibraryRepository.sample();
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return InMemoryLibraryRepository();
  return FirestoreLibraryRepository(FirebaseFirestore.instance, user.uid);
});

final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(
  LibraryNotifier.new,
);

/// Signed in or not. Mock: any sign-in method succeeds.
/// Signed in or not, following the auth service. The router redirects on
/// every change.
class AuthNotifier extends Notifier<bool> {
  @override
  bool build() {
    final sub = ref
        .watch(authServiceProvider)
        .userChanges()
        .listen((u) => state = u != null);
    ref.onDispose(sub.cancel);
    return false;
  }

  AuthService get _service => ref.read(authServiceProvider);

  Future<void> signInWithApple() => _service.signInWithApple();
  Future<void> signInWithGoogle() => _service.signInWithGoogle();
  Future<void> sendEmailLink(String email) => _service.sendEmailLink(email);
  Future<void> signOut() => _service.signOut();
  Future<void> updateName(String name) => _service.updateName(name);
}

final authProvider = NotifierProvider<AuthNotifier, bool>(AuthNotifier.new);

/// Settings that change how the app behaves.
class Settings {
  const Settings({
    this.highContrast = false,
    this.largerText = false,
    this.askAfterGenerating = true,
    this.simulateFailure = false,
    this.notesLeft = 4,
    this.remindersOn = true,
    this.flipToFocus = true,
  });

  final bool highContrast;
  final bool largerText;
  final bool askAfterGenerating;

  /// Developer switch: makes the next generation fail, to test that screen.
  final bool simulateFailure;
  final int notesLeft;

  /// Phone notifications for deadlines and planned focus sessions.
  final bool remindersOn;

  /// Face down starts or resumes focus; picking the phone up pauses it.
  final bool flipToFocus;

  Settings copyWith({
    bool? highContrast,
    bool? largerText,
    bool? askAfterGenerating,
    bool? simulateFailure,
    int? notesLeft,
    bool? remindersOn,
    bool? flipToFocus,
  }) => Settings(
    highContrast: highContrast ?? this.highContrast,
    largerText: largerText ?? this.largerText,
    askAfterGenerating: askAfterGenerating ?? this.askAfterGenerating,
    simulateFailure: simulateFailure ?? this.simulateFailure,
    notesLeft: notesLeft ?? this.notesLeft,
    remindersOn: remindersOn ?? this.remindersOn,
    flipToFocus: flipToFocus ?? this.flipToFocus,
  );
}

class SettingsNotifier extends Notifier<Settings> {
  late Prefs _prefs;

  @override
  Settings build() {
    _prefs = ref.watch(prefsProvider);
    const d = Settings();
    return Settings(
      highContrast: _prefs.getBool('highContrast') ?? d.highContrast,
      largerText: _prefs.getBool('largerText') ?? d.largerText,
      askAfterGenerating:
          _prefs.getBool('askAfterGenerating') ?? d.askAfterGenerating,
      remindersOn: _prefs.getBool('remindersOn') ?? d.remindersOn,
      flipToFocus: _prefs.getBool('flipToFocus') ?? d.flipToFocus,
    );
  }

  /// Changes settings and keeps them for next time (the developer
  /// switches and the free-note count aren't kept).
  void update(Settings Function(Settings) change) {
    state = change(state);
    _prefs
      ..setBool('highContrast', state.highContrast)
      ..setBool('largerText', state.largerText)
      ..setBool('askAfterGenerating', state.askAfterGenerating)
      ..setBool('remindersOn', state.remindersOn)
      ..setBool('flipToFocus', state.flipToFocus);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(
  SettingsNotifier.new,
);

/// Fallback color for a new topic, picked round-robin.
Color nextTopicColor(int count) =>
    AppColors.topicColors[count % AppColors.topicColors.length];

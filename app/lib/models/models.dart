import 'package:flutter/material.dart';

import 'blocks.dart';

export 'blocks.dart';

/// What a snapped slide mostly shows; drives its thumbnail for now.
enum SlideKind { text, chart, diagram }

class Slide {
  const Slide({
    required this.id,
    required this.topicId,
    required this.number,
    required this.kind,
    required this.capturedAt,
    this.noteId,
    this.fromGallery = false,
    this.hash,
    this.bytes,
    this.storagePath,
  });

  final String id;
  final String topicId;
  final int number;
  final SlideKind kind;
  final DateTime capturedAt;

  /// The note this slide went into; null while it's still waiting.
  final String? noteId;
  final bool fromGallery;

  /// SHA-256 of the saved 1600 px image: spots exact duplicates, and lets
  /// the server reuse a reading of the same image.
  final String? hash;

  /// Size of the saved image, for the storage numbers in Settings.
  final int? bytes;

  /// Where the image sits in Cloud Storage once uploaded; null until then.
  final String? storagePath;

  bool get waiting => noteId == null;

  /// Real photo (not sample data) that still has to go up to Storage.
  bool get needsUpload => hash != null && storagePath == null;

  Slide copyWith({
    String? noteId,
    String? storagePath,
    String? topicId,
    int? number,
  }) => Slide(
    id: id,
    topicId: topicId ?? this.topicId,
    number: number ?? this.number,
    kind: kind,
    capturedAt: capturedAt,
    noteId: noteId ?? this.noteId,
    fromGallery: fromGallery,
    hash: hash,
    bytes: bytes,
    storagePath: storagePath ?? this.storagePath,
  );
}

class Topic {
  const Topic({
    required this.id,
    required this.code,
    required this.name,
    required this.color,
    this.kind = TopicKind.classTopic,
    this.starred = false,
  });

  final String id;

  /// The "Unsorted" topic: where Snap puts slides when you haven't picked a
  /// topic. Notes aren't made from it; you sort its slides into topics.
  static const inboxId = 'inbox';
  bool get isInbox => id == inboxId;

  /// Short name shown big ("CSC 414").
  final String code;
  final String name;
  final Color color;
  final TopicKind kind;
  final bool starred;

  /// Two letters for the badge.
  String get initials {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => w[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }
}

enum TopicKind { classTopic, talk }

/// One section of a note; shown as a toggle heading.
class NoteSection {
  const NoteSection({
    required this.title,
    required this.blocks,
    this.expanded = false,
  });

  final String title;
  final List<Block> blocks;
  final bool expanded;

  String get sourceLabel {
    final slides = {
      for (final b in blocks) ...b.sources.map((s) => s.slide),
    }.toList()..sort();
    if (slides.isEmpty) return '';
    if (slides.length == 1) return 'S${slides.first}';
    return 'S${slides.first}–${slides.last}';
  }

  NoteSection copyWith({List<Block>? blocks, bool? expanded, String? title}) =>
      NoteSection(
        title: title ?? this.title,
        blocks: blocks ?? this.blocks,
        expanded: expanded ?? this.expanded,
      );
}

enum StudyStatus { notStudied, learning, studied }

extension StudyStatusLabel on StudyStatus {
  String get label => switch (this) {
    StudyStatus.notStudied => 'Not studied',
    StudyStatus.learning => 'Learning',
    StudyStatus.studied => 'Studied',
  };
}

class Flashcard {
  const Flashcard({
    required this.id,
    required this.question,
    required this.answer,
    required this.slide,
    this.due = true,
  });

  final String id;
  final String question;
  final String answer;
  final int slide;
  final bool due;

  Flashcard copyWith({bool? due}) => Flashcard(
    id: id,
    question: question,
    answer: answer,
    slide: slide,
    due: due ?? this.due,
  );
}

/// What to keep of the slides after a note is made.
enum KeepChoice { slides, textOnly, noteOnly }

class Note {
  const Note({
    required this.id,
    required this.topicId,
    required this.title,
    required this.createdAt,
    required this.slideCount,
    required this.keyPoints,
    required this.sections,
    this.tags = const [],
    this.cards = const [],
    this.status = StudyStatus.notStudied,
    this.keep = KeepChoice.slides,
  });

  final String id;
  final String topicId;
  final String title;
  final DateTime createdAt;
  final int slideCount;
  final List<String> keyPoints;
  final List<NoteSection> sections;
  final List<String> tags;
  final List<Flashcard> cards;
  final StudyStatus status;
  final KeepChoice keep;

  Iterable<Block> get blocks => sections.expand((s) => s.blocks);
  int get tableCount => blocks.whereType<TableBlock>().length;
  int get diagramCount => blocks.whereType<DiagramBlock>().length;

  /// "1 table · 1 diagram" style summary for lists.
  String get contents {
    final parts = <String>[
      if (tableCount > 0) '$tableCount table${tableCount == 1 ? '' : 's'}',
      if (diagramCount > 0)
        '$diagramCount diagram${diagramCount == 1 ? '' : 's'}',
      if (cards.isNotEmpty) '${cards.length} cards',
    ];
    return parts.join(' · ');
  }

  Note copyWith({
    String? title,
    List<NoteSection>? sections,
    List<String>? tags,
    List<Flashcard>? cards,
    StudyStatus? status,
    KeepChoice? keep,
  }) => Note(
    id: id,
    topicId: topicId,
    title: title ?? this.title,
    createdAt: createdAt,
    slideCount: slideCount,
    keyPoints: keyPoints,
    sections: sections ?? this.sections,
    tags: tags ?? this.tags,
    cards: cards ?? this.cards,
    status: status ?? this.status,
    keep: keep ?? this.keep,
  );
}

/// The note with any chart turned into a table (notes don't draw charts).
Note withoutCharts(Note n) {
  if (!n.blocks.any((b) => b is ChartBlock)) return n;
  return n.copyWith(
    sections: [
      for (final s in n.sections)
        s.copyWith(
          blocks: [
            for (final b in s.blocks) b is ChartBlock ? chartAsTable(b) : b,
          ],
        ),
    ],
  );
}

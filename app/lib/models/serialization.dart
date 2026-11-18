/// JSON for everything stored in Firestore. This is also the shape the
/// generation function (B4) writes, so keep the two in step: field names
/// here are the contract.
///
/// Firestore can't hold a list directly inside a list, so table rows are
/// stored as `{cells: [...]}`.
library;

import 'dart:ui' show Color;

import 'models.dart';

typedef Json = Map<String, dynamic>;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

List<String> _strings(Object? v) =>
    v is List ? [for (final x in v) x.toString()] : const [];

List<double> _doubles(Object? v) =>
    v is List ? [for (final x in v) (x as num).toDouble()] : const [];

/// Dates arrive as DateTime (the repository converts Firestore Timestamps
/// first) or as ISO strings (from the server's JSON).
DateTime _date(Object? v) => switch (v) {
  final DateTime d => d,
  final String s => DateTime.tryParse(s) ?? DateTime.now(),
  _ => DateTime.now(),
};

// ---- Sources and blocks -------------------------------------------------

Json sourceToJson(SourceRef s) => {
  'slide': s.slide,
  if (s.region != null) 'region': s.region,
};

SourceRef sourceFromJson(Json j) => SourceRef(
  (j['slide'] as num).toInt(),
  region: j['region'] == null ? null : _doubles(j['region']),
);

Json blockToJson(Block b) {
  final common = <String, dynamic>{
    'id': b.id,
    'sources': [for (final s in b.sources) sourceToJson(s)],
    'confidence': b.confidence,
    if (b.edited) 'edited': true,
  };
  final specific = switch (b) {
    ParagraphBlock() => {
      'type': 'paragraph',
      'text': b.text,
      if (b.highlight != null) 'highlight': b.highlight,
      if (b.addedExplanation) 'addedExplanation': true,
    },
    ListBlock() => {'type': 'list', 'items': b.items, 'ordered': b.ordered},
    CalloutBlock() => {
      'type': 'callout',
      'kind': b.kind.name,
      'lines': b.lines,
      if (b.attribution != null) 'attribution': b.attribution,
    },
    ChartBlock() => {
      'type': 'chart',
      'kind': b.kind.name,
      'title': b.title,
      'labels': b.labels,
      'series': [
        for (final s in b.series) {'name': s.name, 'values': s.values},
      ],
      if (b.xLabel != null) 'xLabel': b.xLabel,
      if (b.yLabel != null) 'yLabel': b.yLabel,
      if (b.editedRows.isNotEmpty)
        'editedRows': (b.editedRows.toList()..sort()),
    },
    DiagramBlock() => {
      'type': 'diagram',
      'preset': b.preset.name,
      'title': b.title,
      'nodes': [
        for (final n in b.nodes)
          {'id': n.id, 'label': n.label, if (n.emphasis) 'emphasis': true},
      ],
      'edges': [
        for (final e in b.edges)
          {'from': e.from, 'to': e.to, if (e.label != null) 'label': e.label},
      ],
    },
    TableBlock() => {
      'type': 'table',
      'header': b.header,
      'rows': [
        for (final r in b.rows) {'cells': r},
      ],
    },
    MathBlock() => {
      'type': 'math',
      'latex': b.latex,
      if (b.chemistry) 'chemistry': true,
    },
    CodeBlock() => {'type': 'code', 'code': b.code, 'language': b.language},
    LabeledImageBlock() => {
      'type': 'labeledImage',
      'title': b.title,
      'pins': [
        for (final p in b.pins) {'x': p.x, 'y': p.y, 'label': p.label},
      ],
    },
    LinkBlock() => {
      'type': 'link',
      'title': b.title,
      'detail': b.detail,
      if (b.url != null) 'url': b.url,
    },
    ImageBlock() => {'type': 'image', 'caption': b.caption},
  };
  return {...common, ...specific};
}

/// Unknown block types (from a newer app or server) become an image block
/// with a note, rather than breaking the whole note.
Block blockFromJson(Json j) {
  final id = j['id'] as String? ?? '';
  final sources = [
    for (final s in (j['sources'] as List? ?? const []))
      sourceFromJson(Json.from(s as Map)),
  ];
  final confidence = (j['confidence'] as num?)?.toDouble() ?? 1;
  final edited = j['edited'] == true;
  switch (j['type']) {
    case 'paragraph':
      return ParagraphBlock(
        id: id,
        text: j['text'] as String? ?? '',
        highlight: j['highlight'] as String?,
        addedExplanation: j['addedExplanation'] == true,
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'list':
      return ListBlock(
        id: id,
        items: _strings(j['items']),
        ordered: j['ordered'] == true,
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'callout':
      return CalloutBlock(
        id: id,
        kind: _enum(CalloutKind.values, j['kind'], CalloutKind.keyPoints),
        lines: _strings(j['lines']),
        attribution: j['attribution'] as String?,
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'chart':
      // Notes show chart data as a table.
      return chartAsTable(
        ChartBlock(
          id: id,
          kind: _enum(ChartKind.values, j['kind'], ChartKind.bar),
          title: j['title'] as String? ?? '',
          labels: _strings(j['labels']),
          series: [
            for (final s in (j['series'] as List? ?? const []))
              ChartSeries(
                name: (s as Map)['name'] as String? ?? '',
                values: _doubles(s['values']),
              ),
          ],
          xLabel: j['xLabel'] as String?,
          yLabel: j['yLabel'] as String?,
          editedRows: {
            for (final r in (j['editedRows'] as List? ?? const []))
              (r as num).toInt(),
          },
          sources: sources,
          confidence: confidence,
          edited: edited,
        ),
      );
    case 'diagram':
      return DiagramBlock(
        id: id,
        preset: _enum(DiagramPreset.values, j['preset'], DiagramPreset.flow),
        title: j['title'] as String? ?? '',
        nodes: [
          for (final n in (j['nodes'] as List? ?? const []))
            DiagramNode(
              (n as Map)['id'] as String,
              n['label'] as String? ?? '',
              emphasis: n['emphasis'] == true,
            ),
        ],
        edges: [
          for (final e in (j['edges'] as List? ?? const []))
            DiagramEdge(
              (e as Map)['from'] as String,
              e['to'] as String,
              label: e['label'] as String?,
            ),
        ],
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'table':
      return TableBlock(
        id: id,
        header: _strings(j['header']),
        rows: [
          for (final r in (j['rows'] as List? ?? const []))
            _strings((r as Map)['cells']),
        ],
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'math':
      return MathBlock(
        id: id,
        latex: j['latex'] as String? ?? '',
        chemistry: j['chemistry'] == true,
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'code':
      return CodeBlock(
        id: id,
        code: j['code'] as String? ?? '',
        language: j['language'] as String? ?? 'text',
        sources: sources,
        confidence: confidence,
        edited: edited,
      );
    case 'labeledImage':
      return LabeledImageBlock(
        id: id,
        title: j['title'] as String? ?? '',
        pins: [
          for (final p in (j['pins'] as List? ?? const []))
            ImagePin(
              ((p as Map)['x'] as num).toDouble(),
              (p['y'] as num).toDouble(),
              p['label'] as String? ?? '',
            ),
        ],
        sources: sources,
        confidence: confidence,
      );
    case 'link':
      return LinkBlock(
        id: id,
        title: j['title'] as String? ?? '',
        detail: j['detail'] as String? ?? '',
        url: j['url'] as String?,
        sources: sources,
        confidence: confidence,
      );
    case 'image':
      return ImageBlock(
        id: id,
        caption: j['caption'] as String? ?? '',
        sources: sources,
        confidence: confidence,
      );
    default:
      return ImageBlock(
        id: id,
        caption: 'This part needs a newer version of the app',
        sources: sources,
        confidence: 0,
      );
  }
}

// ---- Topics, slides, notes ------------------------------------------------

Json topicToJson(Topic t) => {
  'code': t.code,
  'name': t.name,
  'color': t.color.toARGB32(),
  'kind': t.kind.name,
  'starred': t.starred,
};

Topic topicFromJson(String id, Json j) => Topic(
  id: id,
  code: j['code'] as String? ?? '',
  name: j['name'] as String? ?? '',
  color: Color((j['color'] as num?)?.toInt() ?? 0xFFC6F432),
  kind: _enum(TopicKind.values, j['kind'], TopicKind.classTopic),
  starred: j['starred'] == true,
);

Json slideToJson(Slide s) => {
  'topicId': s.topicId,
  'number': s.number,
  'kind': s.kind.name,
  'capturedAt': s.capturedAt,
  'noteId': s.noteId,
  'fromGallery': s.fromGallery,
  if (s.hash != null) 'hash': s.hash,
  if (s.bytes != null) 'bytes': s.bytes,
  if (s.storagePath != null) 'storagePath': s.storagePath,
};

Slide slideFromJson(String id, Json j) => Slide(
  id: id,
  topicId: j['topicId'] as String? ?? '',
  number: (j['number'] as num?)?.toInt() ?? 0,
  kind: _enum(SlideKind.values, j['kind'], SlideKind.text),
  capturedAt: _date(j['capturedAt']),
  noteId: j['noteId'] as String?,
  fromGallery: j['fromGallery'] == true,
  hash: j['hash'] as String?,
  bytes: (j['bytes'] as num?)?.toInt(),
  storagePath: j['storagePath'] as String?,
);

Json cardToJson(Flashcard c) => {
  'id': c.id,
  'question': c.question,
  'answer': c.answer,
  'slide': c.slide,
  'due': c.due,
};

Flashcard cardFromJson(Json j) => Flashcard(
  id: j['id'] as String? ?? '',
  question: j['question'] as String? ?? '',
  answer: j['answer'] as String? ?? '',
  slide: (j['slide'] as num?)?.toInt() ?? 0,
  due: j['due'] != false,
);

Json noteToJson(Note n) => {
  'topicId': n.topicId,
  'title': n.title,
  'createdAt': n.createdAt,
  'slideCount': n.slideCount,
  'keyPoints': n.keyPoints,
  'sections': [
    for (final s in n.sections)
      {
        'title': s.title,
        'expanded': s.expanded,
        'blocks': [for (final b in s.blocks) blockToJson(b)],
      },
  ],
  'tags': n.tags,
  'cards': [for (final c in n.cards) cardToJson(c)],
  'status': n.status.name,
  'keep': n.keep.name,
};

Note noteFromJson(String id, Json j) => Note(
  id: id,
  topicId: j['topicId'] as String? ?? '',
  title: j['title'] as String? ?? '',
  createdAt: _date(j['createdAt']),
  slideCount: (j['slideCount'] as num?)?.toInt() ?? 0,
  keyPoints: _strings(j['keyPoints']),
  sections: [
    for (final s in (j['sections'] as List? ?? const []))
      NoteSection(
        title: (s as Map)['title'] as String? ?? '',
        expanded: s['expanded'] == true,
        blocks: [
          for (final b in (s['blocks'] as List? ?? const []))
            blockFromJson(Json.from(b as Map)),
        ],
      ),
  ],
  tags: _strings(j['tags']),
  cards: [
    for (final c in (j['cards'] as List? ?? const []))
      cardFromJson(Json.from(c as Map)),
  ],
  status: _enum(StudyStatus.values, j['status'], StudyStatus.notStudied),
  keep: _enum(KeepChoice.values, j['keep'], KeepChoice.slides),
);

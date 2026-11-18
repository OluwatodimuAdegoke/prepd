/// The pieces a note is built from. Every block keeps where it came from
/// ([sources]) and how sure the AI was ([confidence]); a user edit sets
/// [edited] but never drops the source links.
library;

class SourceRef {
  const SourceRef(this.slide, {this.region});

  /// Slide number inside the topic, as shown on its chip ("S7").
  final int slide;

  /// Optional box on the slide as fractions of width and height:
  /// left, top, right, bottom. Survives any resize.
  final List<double>? region;

  String get label => 'S$slide';
}

sealed class Block {
  const Block({
    required this.id,
    this.sources = const [],
    this.confidence = 1,
    this.edited = false,
  });

  final String id;
  final List<SourceRef> sources;
  final double confidence;
  final bool edited;

  /// Below this, the block shows a "Check slide" marker.
  static const lowConfidence = 0.7;
  bool get isUnsure => confidence < lowConfidence;
}

class ParagraphBlock extends Block {
  const ParagraphBlock({
    required super.id,
    required this.text,
    this.highlight,
    this.addedExplanation = false,
    super.sources,
    super.confidence,
    super.edited,
  });

  final String text;

  /// A phrase inside [text] the user highlighted.
  final String? highlight;

  /// True when the sentence isn't on the slide; shown with a label.
  final bool addedExplanation;
}

class ListBlock extends Block {
  const ListBlock({
    required super.id,
    required this.items,
    this.ordered = false,
    super.sources,
    super.confidence,
    super.edited,
  });

  final List<String> items;
  final bool ordered;
}

enum CalloutKind { keyPoints, definition, warning, quote, example }

class CalloutBlock extends Block {
  const CalloutBlock({
    required super.id,
    required this.kind,
    required this.lines,
    this.attribution,
    super.sources,
    super.confidence,
    super.edited,
  });

  final CalloutKind kind;
  final List<String> lines;

  /// Who said it, for quotes.
  final String? attribution;
}

enum ChartKind {
  bar,
  groupedBar,
  stackedBar,
  line,
  multiLine,
  pie,
  scatter,
  histogram,
}

extension ChartKindLabel on ChartKind {
  String get label => switch (this) {
    ChartKind.bar => 'Bar',
    ChartKind.groupedBar => 'Grouped bar',
    ChartKind.stackedBar => 'Stacked bar',
    ChartKind.line => 'Line',
    ChartKind.multiLine => 'Multi-line',
    ChartKind.pie => 'Pie',
    ChartKind.scatter => 'Scatter',
    ChartKind.histogram => 'Histogram',
  };
}

class ChartSeries {
  const ChartSeries({required this.name, required this.values});
  final String name;
  final List<double> values;

  ChartSeries copyWith({String? name, List<double>? values}) =>
      ChartSeries(name: name ?? this.name, values: values ?? this.values);
}

class ChartBlock extends Block {
  const ChartBlock({
    required super.id,
    required this.kind,
    required this.title,
    required this.labels,
    required this.series,
    this.xLabel,
    this.yLabel,
    this.editedRows = const {},
    super.sources,
    super.confidence,
    super.edited,
  });

  final ChartKind kind;
  final String title;

  /// One label per point (bar, slice or x position).
  final List<String> labels;
  final List<ChartSeries> series;
  final String? xLabel;
  final String? yLabel;

  /// Rows the user changed by hand, so the editor can mark them.
  final Set<int> editedRows;

  ChartBlock copyWith({
    ChartKind? kind,
    String? title,
    List<String>? labels,
    List<ChartSeries>? series,
    Set<int>? editedRows,
  }) => ChartBlock(
    id: id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    labels: labels ?? this.labels,
    series: series ?? this.series,
    xLabel: xLabel,
    yLabel: yLabel,
    editedRows: editedRows ?? this.editedRows,
    sources: sources,
    confidence: confidence,
    edited: true,
  );
}

enum DiagramPreset { flow, cycle, hierarchy, stack, state, mindMap }

extension DiagramPresetLabel on DiagramPreset {
  String get label => switch (this) {
    DiagramPreset.flow => 'Flowchart',
    DiagramPreset.cycle => 'Cycle',
    DiagramPreset.hierarchy => 'Hierarchy',
    DiagramPreset.stack => 'Layered stack',
    DiagramPreset.state => 'State diagram',
    DiagramPreset.mindMap => 'Mind map',
  };
}

class DiagramNode {
  const DiagramNode(this.id, this.label, {this.emphasis = false});
  final String id;
  final String label;
  final bool emphasis;

  DiagramNode copyWith({String? label, bool? emphasis}) =>
      DiagramNode(id, label ?? this.label, emphasis: emphasis ?? this.emphasis);
}

class DiagramEdge {
  const DiagramEdge(this.from, this.to, {this.label});
  final String from;
  final String to;
  final String? label;
}

class DiagramBlock extends Block {
  const DiagramBlock({
    required super.id,
    required this.preset,
    required this.title,
    required this.nodes,
    this.edges = const [],
    super.sources,
    super.confidence,
    super.edited,
  });

  final DiagramPreset preset;
  final String title;
  final List<DiagramNode> nodes;
  final List<DiagramEdge> edges;

  DiagramNode? node(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// "A leads to B" lines, read by screen readers and the text editor.
  List<String> get outline => [
    for (final e in edges)
      '${node(e.from)?.label ?? e.from} leads to ${node(e.to)?.label ?? e.to}'
          '${e.label == null ? '' : ' (${e.label})'}',
  ];

  DiagramBlock copyWith({
    DiagramPreset? preset,
    List<DiagramNode>? nodes,
    List<DiagramEdge>? edges,
  }) => DiagramBlock(
    id: id,
    preset: preset ?? this.preset,
    title: title,
    nodes: nodes ?? this.nodes,
    edges: edges ?? this.edges,
    sources: sources,
    confidence: confidence,
    edited: true,
  );
}

class TableBlock extends Block {
  const TableBlock({
    required super.id,
    required this.header,
    required this.rows,
    super.sources,
    super.confidence,
    super.edited,
  });

  final List<String> header;
  final List<List<String>> rows;
}

class MathBlock extends Block {
  const MathBlock({
    required super.id,
    required this.latex,
    this.chemistry = false,
    super.sources,
    super.confidence,
    super.edited,
  });

  final String latex;

  /// Written with \ce{...}; rendered as a formatted chemical equation.
  final bool chemistry;
}

class CodeBlock extends Block {
  const CodeBlock({
    required super.id,
    required this.code,
    required this.language,
    super.sources,
    super.confidence,
    super.edited,
  });

  final String code;
  final String language;
}

class ImagePin {
  const ImagePin(this.x, this.y, this.label);

  /// Position as fractions of the image's width and height.
  final double x;
  final double y;
  final String label;
}

class LabeledImageBlock extends Block {
  const LabeledImageBlock({
    required super.id,
    required this.title,
    required this.pins,
    super.sources,
    super.confidence,
  });

  final String title;
  final List<ImagePin> pins;
}

class LinkBlock extends Block {
  const LinkBlock({
    required super.id,
    required this.title,
    required this.detail,
    this.url,
    super.sources,
    super.confidence,
  });

  final String title;
  final String detail;
  final String? url;
}

/// A slide region kept as a picture (circuits, maps, structures...).
class ImageBlock extends Block {
  const ImageBlock({
    required super.id,
    required this.caption,
    super.sources,
    super.confidence,
  });

  final String caption;
}

// ---- Editing text blocks ---------------------------------------------------
//
// Text is stored with light inline markup: **bold**, *italic*, ==highlight==.
// Lists and callouts edit as one line per item.

bool isTextBlock(Block b) =>
    b is ParagraphBlock || b is ListBlock || b is CalloutBlock;

/// The text a person edits for [b]. An older highlight field becomes inline
/// ==markup==, so it keeps working once edited.
String editableText(Block b) => switch (b) {
  ParagraphBlock(:final text, :final highlight) =>
    highlight != null && highlight.isNotEmpty && text.contains(highlight)
        ? text.replaceFirst(highlight, '==$highlight==')
        : text,
  ListBlock(:final items) => items.join('\n'),
  CalloutBlock(:final lines) => lines.join('\n'),
  _ => '',
};

/// [b] with its text replaced by what was typed. Sources stay; the block is
/// marked as edited by you.
Block withEditedText(Block b, String text) {
  List<String> lines() => [
    for (final l in text.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  return switch (b) {
    ParagraphBlock() => ParagraphBlock(
      id: b.id,
      text: text.trim(),
      addedExplanation: b.addedExplanation,
      sources: b.sources,
      confidence: b.confidence,
      edited: true,
    ),
    ListBlock() => ListBlock(
      id: b.id,
      items: lines(),
      ordered: b.ordered,
      sources: b.sources,
      confidence: b.confidence,
      edited: true,
    ),
    CalloutBlock() => CalloutBlock(
      id: b.id,
      kind: b.kind,
      lines: lines(),
      attribution: b.attribution,
      sources: b.sources,
      confidence: b.confidence,
      edited: true,
    ),
    _ => b,
  };
}

/// True when editing left nothing worth keeping.
bool isEmptyText(Block b) => switch (b) {
  ParagraphBlock(:final text) => text.trim().isEmpty,
  ListBlock(:final items) => items.isEmpty,
  CalloutBlock(:final lines) => lines.isEmpty,
  _ => false,
};

/// Notes don't draw charts: a chart's numbers become a plain table, with
/// its labels down the first column and one column per series.
TableBlock chartAsTable(ChartBlock c) {
  String fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  return TableBlock(
    id: c.id,
    header: [
      c.xLabel ?? '',
      for (final s in c.series)
        c.series.length == 1 && c.title.isNotEmpty ? c.title : s.name,
    ],
    rows: [
      for (var i = 0; i < c.labels.length; i++)
        [
          c.labels[i],
          for (final s in c.series) i < s.values.length ? fmt(s.values[i]) : '',
        ],
    ],
    sources: c.sources,
    confidence: c.confidence,
    edited: c.edited,
  );
}

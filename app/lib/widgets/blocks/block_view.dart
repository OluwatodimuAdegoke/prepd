import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../common.dart';
import 'diagram_view.dart';
import 'inline_text.dart';

/// Renders any note block. Visual blocks sit in a card with their source
/// chip; text blocks flow like a document.
class BlockView extends StatelessWidget {
  const BlockView({
    super.key,
    required this.block,
    required this.onSource,
    this.onEdit,
  });

  final Block block;
  final ValueChanged<SourceRef> onSource;

  /// Opens the editor for charts and diagrams.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final b = block;
    return switch (b) {
      ParagraphBlock() => _Paragraph(b, onSource),
      ListBlock() => _List(b),
      CalloutBlock() => _Callout(b),
      ChartBlock() => BlockView(
        block: chartAsTable(b),
        onSource: onSource,
        onEdit: onEdit,
      ),
      DiagramBlock() => _VisualCard(
        title: b.title,
        kind: b.preset.label,
        block: b,
        onSource: onSource,
        onEdit: onEdit,
        child: DiagramView(diagram: b),
      ),
      TableBlock() => _VisualCard(
        title: 'Table',
        block: b,
        onSource: onSource,
        onEdit: onEdit,
        child: _Table(b),
      ),
      MathBlock() => _VisualCard(
        title: b.chemistry ? 'Chemical equation' : 'Formula',
        block: b,
        onSource: onSource,
        onEdit: onEdit,
        child: _MathView(b),
      ),
      CodeBlock() => _VisualCard(
        title: b.language,
        block: b,
        onSource: onSource,
        onEdit: onEdit,
        child: _Code(b),
      ),
      LabeledImageBlock() => _VisualCard(
        title: b.title,
        kind: 'Labeled image',
        block: b,
        onSource: onSource,
        child: _LabeledImage(b),
      ),
      LinkBlock() => _Link(b, onSource),
      ImageBlock() => _VisualCard(
        title: b.caption,
        kind: 'Kept as image',
        block: b,
        onSource: onSource,
        child: _ImagePlaceholder(b),
      ),
    };
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.b, this.onSource);
  final ParagraphBlock b;
  final ValueChanged<SourceRef> onSource;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 15.5,
      height: 1.55,
      color: AppColors.ink,
      decoration: b.isUnsure ? TextDecoration.underline : null,
      decorationStyle: TextDecorationStyle.dashed,
      decorationColor: AppColors.accent,
      decorationThickness: 2,
    );
    final spans = inlineSpans(editableText(b), style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (b.addedExplanation)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'ADDED EXPLANATION · not on the slide',
              style: TextStyle(
                fontSize: 11.5,
                letterSpacing: 0.4,
                fontWeight: FontWeight.w700,
                color: AppColors.muted.withValues(alpha: 0.9),
              ),
            ),
          ),
        Text.rich(TextSpan(children: spans), style: style),
        if (b.isUnsure || b.sources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (b.isUnsure)
                  OutlinedButton(
                    onPressed: () => onSource(b.sources.first),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: BorderSide(color: AppColors.accent),
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                    ),
                    child: const Text(
                      'Check slide',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                for (final s in b.sources)
                  SourceChip(label: s.label, onTap: () => onSource(s)),
              ],
            ),
          ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List(this.b);
  final ListBlock b;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < b.items.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    b.ordered ? '${i + 1}.' : '•',
                    style: TextStyle(color: AppColors.muted, fontSize: 15.5),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: inlineSpans(b.items[i], const TextStyle()),
                    ),
                    style: const TextStyle(fontSize: 15.5, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout(this.b);
  final CalloutBlock b;

  @override
  Widget build(BuildContext context) {
    final (icon, label, bg) = switch (b.kind) {
      CalloutKind.keyPoints => (
        Icons.lightbulb_outline,
        'Key points',
        AppColors.surface,
      ),
      CalloutKind.definition => (
        Icons.menu_book_outlined,
        'Definition',
        AppColors.surface,
      ),
      CalloutKind.warning => (
        Icons.warning_amber_rounded,
        'Watch out',
        AppColors.surface,
      ),
      CalloutKind.quote => (Icons.format_quote, 'Quote', AppColors.surface),
      CalloutKind.example => (
        Icons.calculate_outlined,
        'Worked example',
        AppColors.fill,
      ),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                for (final (i, line) in b.lines.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      TextSpan(
                        children: inlineSpans(
                          b.kind == CalloutKind.keyPoints ? '• $line' : line,
                          const TextStyle(),
                        ),
                      ),
                      style: b.kind == CalloutKind.quote
                          ? const TextStyle(
                              fontSize: 16,
                              fontStyle: FontStyle.italic,
                              height: 1.45,
                            )
                          : b.kind == CalloutKind.example &&
                                i == b.lines.length - 1
                          ? AppText.mono(13.5)
                          : const TextStyle(fontSize: 14, height: 1.45),
                    ),
                  ),
                if (b.attribution != null)
                  Text(
                    '— ${b.attribution}',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VisualCard extends StatelessWidget {
  const _VisualCard({
    required this.title,
    required this.block,
    required this.onSource,
    required this.child,
    this.kind,
    this.onEdit,
  });

  final String title;
  final String? kind;
  final Block block;
  final ValueChanged<SourceRef> onSource;
  final VoidCallback? onEdit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: block.isUnsure
            ? Border.all(color: AppColors.accent, style: BorderStyle.solid)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    if (kind != null || block.edited)
                      Text(
                        [?kind, if (block.edited) 'edited by you'].join(' · '),
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: 'Edit',
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.muted,
                  ),
                ),
              for (final s in block.sources.take(1))
                SourceChip(label: s.label, onTap: () => onSource(s)),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table(this.b);
  final TableBlock b;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 36,
        dataRowMaxHeight: 44,
        horizontalMargin: 8,
        columnSpacing: 20,
        headingTextStyle: TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        columns: [for (final h in b.header) DataColumn(label: Text(h))],
        rows: [
          for (final r in b.rows)
            DataRow(cells: [for (final c in r) DataCell(Text(c))]),
        ],
      ),
    );
  }
}

class _MathView extends StatelessWidget {
  const _MathView(this.b);
  final MathBlock b;

  @override
  Widget build(BuildContext context) {
    if (b.chemistry) {
      return Center(
        child: Column(
          children: [
            Text(
              chemistryText(b.latex),
              style: const TextStyle(fontSize: 20, fontFamily: 'serif'),
            ),
            const SizedBox(height: 6),
            Text(b.latex, style: AppText.mono(11.5, color: AppColors.muted)),
          ],
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Math.tex(
          b.latex,
          textStyle: TextStyle(fontSize: 20, color: AppColors.ink),
          onErrorFallback: (e) =>
              Text(b.latex, style: AppText.mono(14, color: AppColors.muted)),
        ),
      ),
    );
  }
}

final _sub = {
  '0': '₀',
  '1': '₁',
  '2': '₂',
  '3': '₃',
  '4': '₄',
  '5': '₅',
  '6': '₆',
  '7': '₇',
  '8': '₈',
  '9': '₉',
};

/// Turns `\ce{2H2 + O2 -> 2H2O}` into "2H₂ + O₂ → 2H₂O".
String chemistryText(String latex) {
  final inner = RegExp(r'\\ce\{(.*)\}').firstMatch(latex)?.group(1) ?? latex;
  return inner
      .split(' ')
      .map((token) {
        if (token == '->') return '→';
        if (token == '<=>') return '⇌';
        if (token == '+') return '+';
        final lead = RegExp(r'^\d+').firstMatch(token)?.group(0) ?? '';
        final rest = token
            .substring(lead.length)
            .replaceAllMapped(
              RegExp(r'(?<=[A-Za-z\)])(\d+)'),
              (m) => m.group(1)!.split('').map((d) => _sub[d]!).join(),
            );
        return '$lead$rest';
      })
      .join(' ');
}

class _Code extends StatelessWidget {
  const _Code(this.b);
  final CodeBlock b;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.ground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(b.code, style: AppText.mono(12.5)),
      ),
    );
  }
}

class _LabeledImage extends StatelessWidget {
  const _LabeledImage(this.b);
  final LabeledImageBlock b;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth, h = box.maxHeight;
              Widget oval(
                double l,
                double t,
                double ow,
                double oh,
                Color fill,
                Color line,
              ) => Positioned(
                left: l * w,
                top: t * h,
                width: ow * w,
                height: oh * h,
                child: Container(
                  decoration: BoxDecoration(
                    color: fill,
                    border: Border.all(color: line, width: 2.5),
                    borderRadius: BorderRadius.all(
                      Radius.elliptical(ow * w / 2, oh * h / 2),
                    ),
                  ),
                ),
              );
              return ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  color: AppColors.paper,
                  child: Stack(
                    children: [
                      // Stand-in drawing until real slide crops exist.
                      oval(
                        0.1,
                        0.1,
                        0.8,
                        0.8,
                        const Color(0xFFF3D9C9),
                        const Color(0xFFD9A68A),
                      ),
                      oval(
                        0.4,
                        0.32,
                        0.2,
                        0.3,
                        const Color(0xFFB9A3D9),
                        const Color(0xFF8E74BF),
                      ),
                      oval(
                        0.66,
                        0.56,
                        0.14,
                        0.12,
                        const Color(0xFFF2B8A0),
                        const Color(0xFFD07A5A),
                      ),
                      oval(
                        0.24,
                        0.62,
                        0.12,
                        0.1,
                        const Color(0xFFF2B8A0),
                        const Color(0xFFD07A5A),
                      ),
                      for (final (i, p) in b.pins.indexed)
                        Positioned(
                          left: p.x * w - 12,
                          top: p.y * h - 12,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: AppColors.ground,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.accent,
                                width: 2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        for (final (i, p) in b.pins.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(p.label, style: const TextStyle(fontSize: 14.5)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.b, this.onSource);
  final LinkBlock b;
  final ValueChanged<SourceRef> onSource;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      radius: 14,
      padding: const EdgeInsets.all(14),
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Opens ${b.title} (link opening comes with the backend)',
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.link, color: AppColors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  b.detail,
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          for (final s in b.sources.take(1))
            SourceChip(label: s.label, onTap: () => onSource(s)),
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder(this.b);
  final ImageBlock b;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.image_outlined,
          size: 40,
          color: AppColors.paperLine,
        ),
      ),
    );
  }
}

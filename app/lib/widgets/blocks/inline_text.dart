import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// Inline markup in note text: **bold**, *italic*, ==highlight==.
/// A marker only counts when it has a partner later in the text, so a lone
/// "*" (as in "a * b") stays a plain star.
enum Mark {
  bold('**'),
  highlight('=='),
  italic('*');

  const Mark(this.token);
  final String token;
}

class InlineRun {
  const InlineRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.highlight = false,
    this.marker = false,
  });
  final String text;
  final bool bold;
  final bool italic;
  final bool highlight;

  /// The markup characters themselves (shown faintly while editing).
  final bool marker;
}

List<InlineRun> parseInline(String text) {
  final runs = <InlineRun>[];
  var bold = false, italic = false, highlight = false;
  final buf = StringBuffer();

  void flush() {
    if (buf.isEmpty) return;
    runs.add(
      InlineRun(
        buf.toString(),
        bold: bold,
        italic: italic,
        highlight: highlight,
      ),
    );
    buf.clear();
  }

  var i = 0;
  while (i < text.length) {
    Mark? hit;
    for (final m in Mark.values) {
      if (!text.startsWith(m.token, i)) continue;
      final open = switch (m) {
        Mark.bold => bold,
        Mark.italic => italic,
        Mark.highlight => highlight,
      };
      // Opening needs a closing partner ahead; closing always counts.
      if (open || _hasPartner(text, m, i + m.token.length)) hit = m;
      break;
    }
    if (hit == null) {
      buf.write(text[i]);
      i++;
      continue;
    }
    flush();
    runs.add(
      InlineRun(
        hit.token,
        bold: bold,
        italic: italic,
        highlight: highlight,
        marker: true,
      ),
    );
    switch (hit) {
      case Mark.bold:
        bold = !bold;
      case Mark.italic:
        italic = !italic;
      case Mark.highlight:
        highlight = !highlight;
    }
    i += hit.token.length;
  }
  flush();
  return runs;
}

bool _hasPartner(String text, Mark m, int from) {
  var at = text.indexOf(m.token, from);
  while (at >= 0) {
    // A "*" that is half of "**" isn't an italic partner.
    if (m == Mark.italic &&
        (text.startsWith('**', at) || (at > 0 && text[at - 1] == '*'))) {
      at = text.indexOf(m.token, at + 2);
      continue;
    }
    return at > from; // empty pairs ("****") don't count
  }
  return false;
}

TextStyle _styleFor(InlineRun r, TextStyle base) => base.copyWith(
  fontWeight: r.bold ? FontWeight.w800 : base.fontWeight,
  fontStyle: r.italic ? FontStyle.italic : base.fontStyle,
  backgroundColor: r.highlight
      ? AppColors.accent.withValues(alpha: 0.28)
      : null,
);

/// Spans for reading: markers hidden.
List<InlineSpan> inlineSpans(String text, TextStyle base) => [
  for (final r in parseInline(text))
    if (!r.marker) TextSpan(text: r.text, style: _styleFor(r, base)),
];

/// Plain text with markup removed (search, screen readers, exports).
String plainText(String text) =>
    parseInline(text).where((r) => !r.marker).map((r) => r.text).join();

/// A text field controller that shows the styling while you type, with the
/// markers drawn small and faint.
class MarkupController extends TextEditingController {
  MarkupController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    return TextSpan(
      style: base,
      children: [
        for (final r in parseInline(text))
          TextSpan(
            text: r.text,
            style: r.marker
                ? base.copyWith(
                    color: AppColors.faint,
                    fontWeight: FontWeight.w400,
                  )
                : _styleFor(r, base),
          ),
      ],
    );
  }

  /// Wraps the selection in [m], or unwraps it if it is already wrapped.
  /// With nothing selected, inserts an empty pair and puts the cursor inside.
  void toggle(Mark m) {
    final t = m.token;
    var sel = selection;
    if (!sel.isValid) sel = TextSelection.collapsed(offset: text.length);
    final start = sel.start, end = sel.end;
    final before = text.substring(0, start);
    final inside = text.substring(start, end);
    final after = text.substring(end);

    if (before.endsWith(t) && after.startsWith(t)) {
      value = TextEditingValue(
        text:
            before.substring(0, before.length - t.length) +
            inside +
            after.substring(t.length),
        selection: TextSelection(
          baseOffset: start - t.length,
          extentOffset: end - t.length,
        ),
      );
    } else if (inside.startsWith(t) &&
        inside.endsWith(t) &&
        inside.length >= 2 * t.length) {
      final bare = inside.substring(t.length, inside.length - t.length);
      value = TextEditingValue(
        text: before + bare + after,
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + bare.length,
        ),
      );
    } else {
      value = TextEditingValue(
        text: '$before$t$inside$t$after',
        selection: inside.isEmpty
            ? TextSelection.collapsed(offset: start + t.length)
            : TextSelection(
                baseOffset: start + t.length,
                extentOffset: end + t.length,
              ),
      );
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/blocks/block_view.dart' show chemistryText;
import '../../widgets/common.dart';

/// Which block an editor works on: an existing one, or a new one to insert
/// (after [afterId], or at the end of [section]) when you tap Done.
class BlockTarget {
  const BlockTarget({
    required this.noteId,
    required this.blockId,
    this.afterId,
    this.section,
  });

  final String noteId;

  /// 'new' for a block that doesn't exist yet.
  final String blockId;
  final String? afterId;
  final int? section;

  bool get isNew => blockId == 'new';
}

/// Shared frame: close, title, Done, then the editor body.
class _EditorFrame extends StatelessWidget {
  const _EditorFrame({
    required this.title,
    required this.onDone,
    required this.child,
  });

  final String title;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.close,
                    label: 'Cancel',
                    onTap: () => context.pop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: display(22))),
                  PillButton(
                    label: 'Done',
                    height: 40,
                    expand: false,
                    onTap: onDone,
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Finds the block being edited, or null for a new one.
T? _existing<T extends Block>(WidgetRef ref, BlockTarget t) {
  if (t.isNew) return null;
  final note = ref.read(libraryProvider).note(t.noteId);
  return note?.blocks
      .whereType<T>()
      .where((b) => b.id == t.blockId)
      .firstOrNull;
}

/// Saves: replaces the old block, or inserts the new one where asked.
void _save(WidgetRef ref, BlockTarget t, Block block) {
  final lib = ref.read(libraryProvider.notifier);
  if (t.isNew) {
    lib.insertBlock(t.noteId, block, afterId: t.afterId, section: t.section);
  } else {
    lib.replaceBlock(t.noteId, block);
  }
}

String _newId() => 'b-${DateTime.now().microsecondsSinceEpoch}';

// ---- Table -----------------------------------------------------------------

class TableEditorScreen extends ConsumerStatefulWidget {
  const TableEditorScreen({super.key, required this.target});
  final BlockTarget target;

  @override
  ConsumerState<TableEditorScreen> createState() => _TableEditorState();
}

class _TableEditorState extends ConsumerState<TableEditorScreen> {
  late final TableBlock? _old = _existing<TableBlock>(ref, widget.target);

  /// Row 0 is the header.
  late final List<List<TextEditingController>> _cells = [
    for (final row
        in _old == null
            ? const [
                ['', ''],
                ['', ''],
              ]
            : [_old.header, ..._old.rows])
      [for (final c in row) TextEditingController(text: c)],
  ];

  int get _cols => _cells.first.length;

  @override
  void dispose() {
    for (final row in _cells) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _addRow() => setState(
    () => _cells.add([for (var i = 0; i < _cols; i++) TextEditingController()]),
  );

  void _addColumn() => setState(() {
    for (final row in _cells) {
      row.add(TextEditingController());
    }
  });

  void _removeRow(int r) => setState(() {
    for (final c in _cells.removeAt(r)) {
      c.dispose();
    }
  });

  void _removeColumn(int col) => setState(() {
    for (final row in _cells) {
      row.removeAt(col).dispose();
    }
  });

  void _done() {
    final header = [for (final c in _cells.first) c.text.trim()];
    final rows = [
      for (final row in _cells.skip(1))
        if (row.any((c) => c.text.trim().isNotEmpty))
          [for (final c in row) c.text.trim()],
    ];
    _save(
      ref,
      widget.target,
      TableBlock(
        id: _old?.id ?? _newId(),
        header: header,
        rows: rows,
        sources: _old?.sources ?? const [],
        confidence: _old?.confidence ?? 1,
        edited: true,
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    const cellW = 132.0;
    return _EditorFrame(
      title: _old == null ? 'New table' : 'Edit table',
      onDone: _done,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'The first row is the header. Empty rows are dropped when you tap Done.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (r, row) in _cells.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        for (final (c, cell) in row.indexed)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: SizedBox(
                              width: cellW,
                              child: TextField(
                                controller: cell,
                                style: TextStyle(
                                  fontWeight: r == 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: r == 0 ? 'Column ${c + 1}' : '',
                                  fillColor: r == 0 ? AppColors.fill : null,
                                ),
                              ),
                            ),
                          ),
                        if (r > 0)
                          IconButton(
                            tooltip: 'Remove row',
                            onPressed: _cells.length > 2
                                ? () => _removeRow(r)
                                : null,
                            icon: Icon(
                              Icons.close,
                              color: AppColors.muted,
                              size: 20,
                            ),
                          ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    for (var c = 0; c < _cols; c++)
                      SizedBox(
                        width: cellW + 6,
                        child: Center(
                          child: TextButton(
                            onPressed: _cols > 1
                                ? () => _removeColumn(c)
                                : null,
                            child: Text(
                              'Remove column',
                              style: TextStyle(
                                color: _cols > 1
                                    ? AppColors.danger
                                    : AppColors.faint,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Row',
                  icon: Icons.add,
                  style: PillStyle.surface,
                  height: 46,
                  onTap: _addRow,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  label: 'Column',
                  icon: Icons.add,
                  style: PillStyle.surface,
                  height: 46,
                  onTap: _addColumn,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- Formula ---------------------------------------------------------------

class MathEditorScreen extends ConsumerStatefulWidget {
  const MathEditorScreen({super.key, required this.target});
  final BlockTarget target;

  @override
  ConsumerState<MathEditorScreen> createState() => _MathEditorState();
}

class _MathEditorState extends ConsumerState<MathEditorScreen> {
  late final MathBlock? _old = _existing<MathBlock>(ref, widget.target);
  late final _src = TextEditingController(text: _old?.latex ?? '');
  late bool _chem = _old?.chemistry ?? false;
  final _focus = FocusNode();

  /// Quick inserts; the cursor lands where the "|" is.
  static const _mathSnippets = [
    ('a/b', r'\frac{|}{}'),
    ('√', r'\sqrt{|}'),
    ('x²', '^{|}'),
    ('x₁', '_{|}'),
    ('Σ', r'\sum_{|}^{}'),
    ('∫', r'\int_{|}^{}'),
    ('π', r'\pi'),
    ('θ', r'\theta'),
    ('≤', r'\le'),
    ('≠', r'\ne'),
    ('×', r'\times'),
    ('→', r'\to'),
  ];
  static const _chemSnippets = [('→', ' -> '), ('⇌', ' <=> '), ('+', ' + ')];

  @override
  void dispose() {
    _src.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _insert(String snippet) {
    final at = snippet.indexOf('|');
    final text = snippet.replaceFirst('|', '');
    final sel = _src.selection.isValid
        ? _src.selection
        : TextSelection.collapsed(offset: _src.text.length);
    final next = _src.text.replaceRange(sel.start, sel.end, text);
    _src.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: sel.start + (at < 0 ? text.length : at),
      ),
    );
    _focus.requestFocus();
    setState(() {});
  }

  /// Chemistry is stored as \ce{...}; the box shows just the inside.
  String get _stored {
    final raw = _src.text.trim();
    if (!_chem) return raw;
    return raw.startsWith(r'\ce{') ? raw : '\\ce{$raw}';
  }

  void _done() {
    if (_src.text.trim().isEmpty) {
      context.pop();
      return;
    }
    _save(
      ref,
      widget.target,
      MathBlock(
        id: _old?.id ?? _newId(),
        latex: _stored,
        chemistry: _chem,
        sources: _old?.sources ?? const [],
        confidence: _old?.confidence ?? 1,
        edited: true,
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final snippets = _chem ? _chemSnippets : _mathSnippets;
    return _EditorFrame(
      title: _old == null ? 'New formula' : 'Edit formula',
      onDone: _done,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          AppCard(
            child: SizedBox(
              height: 90,
              child: Center(
                child: _src.text.trim().isEmpty
                    ? Text(
                        'Preview shows here',
                        style: TextStyle(color: AppColors.muted),
                      )
                    : _chem
                    ? Text(
                        chemistryText(_stored),
                        style: const TextStyle(
                          fontSize: 22,
                          fontFamily: 'serif',
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Math.tex(
                          _src.text,
                          textStyle: TextStyle(
                            fontSize: 22,
                            color: AppColors.ink,
                          ),
                          onErrorFallback: (e) => Text(
                            'Can’t show this yet: ${e.message}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.danger,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Math')),
              ButtonSegment(value: true, label: Text('Chemistry')),
            ],
            selected: {_chem},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _chem = s.first;
              final t = _src.text.trim();
              if (!_chem && t.startsWith(r'\ce{') && t.endsWith('}')) {
                _src.text = t.substring(4, t.length - 1);
              }
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _src,
            focusNode: _focus,
            autofocus: _old == null,
            maxLines: null,
            onChanged: (_) => setState(() {}),
            style: AppText.mono(15),
            decoration: InputDecoration(
              labelText: _chem ? 'Chemical equation' : 'Formula (LaTeX)',
              hintText: _chem
                  ? '2H2 + O2 -> 2H2O'
                  : r'x = \frac{-b \pm \sqrt{b^2-4ac}}{2a}',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, snippet) in snippets)
                ActionChip(
                  label: Text(label),
                  onPressed: () => _insert(snippet),
                ),
            ],
          ),
          if (_chem) ...[
            const SizedBox(height: 10),
            Text(
              'Type formulas plainly: numbers after letters become subscripts (H2O → H₂O).',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

// ---- Code ------------------------------------------------------------------

class CodeEditorScreen extends ConsumerStatefulWidget {
  const CodeEditorScreen({super.key, required this.target});
  final BlockTarget target;

  @override
  ConsumerState<CodeEditorScreen> createState() => _CodeEditorState();
}

class _CodeEditorState extends ConsumerState<CodeEditorScreen> {
  late final CodeBlock? _old = _existing<CodeBlock>(ref, widget.target);
  late final _code = TextEditingController(text: _old?.code ?? '');
  late String _language = _old?.language ?? 'python';

  static const _languages = [
    'python',
    'java',
    'c',
    'cpp',
    'javascript',
    'typescript',
    'sql',
    'dart',
    'kotlin',
    'swift',
    'go',
    'rust',
    'html',
    'css',
    'bash',
    'pseudocode',
    'text',
  ];

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// Tab inserts four spaces (indentation matters in code).
  void _indent() {
    final sel = _code.selection.isValid
        ? _code.selection
        : TextSelection.collapsed(offset: _code.text.length);
    _code.value = TextEditingValue(
      text: _code.text.replaceRange(sel.start, sel.end, '    '),
      selection: TextSelection.collapsed(offset: sel.start + 4),
    );
  }

  void _done() {
    if (_code.text.trim().isEmpty) {
      context.pop();
      return;
    }
    _save(
      ref,
      widget.target,
      CodeBlock(
        id: _old?.id ?? _newId(),
        code: _code.text.replaceAll(RegExp(r'\s+$'), ''),
        language: _language,
        sources: _old?.sources ?? const [],
        confidence: _old?.confidence ?? 1,
        edited: true,
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final options = {..._languages, _language}.toList();
    return _EditorFrame(
      title: _old == null ? 'New code' : 'Edit code',
      onDone: _done,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _language,
                  decoration: const InputDecoration(
                    labelText: 'Language',
                    isDense: true,
                  ),
                  items: [
                    for (final l in options)
                      DropdownMenuItem(value: l, child: Text(l)),
                  ],
                  onChanged: (v) => setState(() => _language = v ?? _language),
                ),
              ),
              const SizedBox(width: 10),
              PillButton(
                label: 'Tab',
                icon: Icons.keyboard_tab,
                style: PillStyle.surface,
                height: 48,
                expand: false,
                onTap: _indent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.ground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _code,
              autofocus: _old == null,
              maxLines: null,
              minLines: 10,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              enableSuggestions: false,
              style: AppText.mono(13.5),
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Paste or type code',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

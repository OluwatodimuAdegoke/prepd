import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' hide Block;

import '../../models/models.dart';
import '../../providers/edit_history.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/blocks/block_view.dart';
import '../../widgets/blocks/inline_text.dart';
import '../../widgets/common.dart';
import '../../widgets/slide_image.dart';

/// A note as a Notion-style page: icon, title, properties, then the note
/// itself in fold-out sections, with Slides and Cards one tab away.
class NoteScreen extends ConsumerStatefulWidget {
  const NoteScreen({super.key, required this.noteId});

  final String noteId;

  @override
  ConsumerState<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends ConsumerState<NoteScreen> {
  int _tab = 0;

  /// The text block being typed into, if any.
  String? _editingId;
  final _text = MarkupController();
  final _focus = FocusNode();
  final _editorKey = GlobalKey();

  /// A block added by hand and not typed into yet: its first save joins
  /// the "added" undo step, so one Undo removes it.
  String? _freshId;

  /// Brings the block being edited into view and focuses it.
  void _revealEditor() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _editorKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.3,
          duration: const Duration(milliseconds: 200),
        );
      }
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  LibraryNotifier get _lib => ref.read(libraryProvider.notifier);

  void _startEditing(Block b) {
    _commit();
    _text.text = editableText(b);
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    setState(() => _editingId = b.id);
    _revealEditor();
  }

  /// Saves what was typed (one undo step). Emptied blocks are removed.
  void _commit() {
    final id = _editingId;
    if (id == null) return;
    final note = ref.read(libraryProvider).note(widget.noteId);
    final block = note?.blocks.where((b) => b.id == id).firstOrNull;
    if (block != null) {
      final edited = withEditedText(block, _text.text);
      final fresh = id == _freshId;
      if (isEmptyText(edited)) {
        _lib.deleteBlock(widget.noteId, id, record: !fresh);
      } else if (editableText(block) != _text.text) {
        _lib.replaceBlock(widget.noteId, edited, record: !fresh);
      }
    }
    _freshId = null;
    if (mounted) setState(() => _editingId = null);
  }

  String _newId() => 'b-${DateTime.now().microsecondsSinceEpoch}';

  /// The full-screen editor for blocks that aren't typed inline.
  String? _editorRoute(Note note, Block b) => switch (b) {
    DiagramBlock() => '/note/${note.id}/diagram/${b.id}',
    TableBlock() => '/note/${note.id}/table/${b.id}',
    MathBlock() => '/note/${note.id}/math/${b.id}',
    CodeBlock() => '/note/${note.id}/code/${b.id}',
    _ => null,
  };

  /// Adds a text block (after [afterId], or at the end of the last open
  /// section) and starts typing in it.
  void _addTextBlock(Note note, _NewBlock kind, {String? afterId}) {
    _commit();
    final lastOpenSection = note.sections.lastIndexWhere((s) => s.expanded);
    final editor = switch (kind) {
      _NewBlock.table => 'table',
      _NewBlock.formula => 'math',
      _NewBlock.code => 'code',
      _ => null,
    };
    if (editor != null) {
      final section = lastOpenSection < 0
          ? note.sections.length - 1
          : lastOpenSection;
      context.push(
        '/note/${note.id}/$editor/new?section=$section${afterId == null ? '' : '&after=$afterId'}',
      );
      return;
    }
    final id = _newId();
    final block = switch (kind) {
      _NewBlock.text => ParagraphBlock(id: id, text: '', edited: true),
      _NewBlock.bullets => ListBlock(id: id, items: const [], edited: true),
      _NewBlock.numbers => ListBlock(
        id: id,
        items: const [],
        ordered: true,
        edited: true,
      ),
      _NewBlock.keyPoint => CalloutBlock(
        id: id,
        kind: CalloutKind.keyPoints,
        lines: const [],
        edited: true,
      ),
      _NewBlock.table ||
      _NewBlock.formula ||
      _NewBlock.code => throw StateError('opens an editor'),
      _NewBlock.quote => CalloutBlock(
        id: id,
        kind: CalloutKind.quote,
        lines: const [],
        edited: true,
      ),
    };
    final lastOpen = note.sections.lastIndexWhere((s) => s.expanded);
    _lib.insertBlock(
      note.id,
      block,
      afterId: afterId,
      section: lastOpen < 0 ? note.sections.length - 1 : lastOpen,
    );
    _text.text = '';
    _freshId = id;
    setState(() => _editingId = id);
    _revealEditor();
  }

  Future<void> _chooseNewBlock(Note note, {String? afterId}) async {
    final kind = await showModalBottomSheet<_NewBlock>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final k in _NewBlock.values)
              ListTile(
                leading: Icon(k.icon, color: AppColors.accentText),
                title: Text(k.label),
                onTap: () => Navigator.pop(sheet, k),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (kind != null && mounted) _addTextBlock(note, kind, afterId: afterId);
  }

  Future<void> _blockMenu(Note note, Block b) async {
    _commit();
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(String key, IconData icon, String label, {Color? color}) =>
            ListTile(
              leading: Icon(icon, color: color ?? AppColors.ink),
              title: Text(label, style: TextStyle(color: color)),
              onTap: () => Navigator.pop(sheet, key),
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isTextBlock(b) || _editorRoute(note, b) != null)
                item('edit', Icons.edit_outlined, 'Edit'),
              item('up', Icons.arrow_upward, 'Move up'),
              item('down', Icons.arrow_downward, 'Move down'),
              item('add', Icons.add, 'Add a block below'),
              item(
                'delete',
                Icons.delete_outline,
                'Delete',
                color: AppColors.danger,
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (!mounted) return;
    switch (action) {
      case 'edit':
        final route = _editorRoute(note, b);
        if (route != null) {
          context.push(route);
        } else {
          _startEditing(b);
        }
      case 'up':
        _lib.moveBlock(note.id, b.id, -1);
      case 'down':
        _lib.moveBlock(note.id, b.id, 1);
      case 'add':
        await _chooseNewBlock(note, afterId: b.id);
      case 'delete':
        _lib.deleteBlock(note.id, b.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Block deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _lib.undo(note.id),
            ),
          ),
        );
    }
  }

  Future<void> _renameNote(Note note) async {
    final controller = TextEditingController(text: note.title);
    final title = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Note title'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    // Not disposed here: the dialog is still animating closed and uses it.
    if (title != null) _lib.renameNote(note.id, title);
  }

  Future<void> _renameSection(Note note, int index) async {
    final controller = TextEditingController(text: note.sections[index].title);
    final title = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Section title'),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title != null) _lib.renameSection(note.id, index, title);
  }

  Widget _editor(Block b) {
    final hint = switch (b) {
      ListBlock() => 'One item per line',
      CalloutBlock() => 'One point per line',
      _ => 'Type here',
    };
    return Container(
      key: _editorKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent, width: 1.5),
      ),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        style: TextStyle(fontSize: 15.5, height: 1.55, color: AppColors.ink),
        decoration: InputDecoration(
          hintText: hint,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final note = lib.note(widget.noteId);
    if (note == null) {
      return const Scaffold(
        body: Center(child: Text('This note was deleted.')),
      );
    }
    final topic = lib.topic(note.topicId);
    final history = ref.watch(editHistoryProvider)[note.id] ?? (0, 0);
    final slides = lib.slides.where((s) => s.noteId == note.id).toList()
      ..sort((a, b) => a.number.compareTo(b.number));

    void openSource(SourceRef s) {
      final slide = slides.where((x) => x.number == s.slide).firstOrNull;
      showSourceSheet(
        context,
        topicCode: topic?.code ?? '',
        source: s,
        keep: note.keep,
        kind: slide?.kind ?? SlideKind.chart,
        slide: slide,
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleIconButton(
                        icon: Icons.arrow_back,
                        label: 'Back',
                        onTap: () {
                          _commit();
                          context.pop();
                        },
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '${topic?.code ?? ''} / '),
                              TextSpan(
                                text: note.title,
                                style: TextStyle(color: AppColors.ink),
                              ),
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.ios_share,
                        label: 'Share and export',
                        onTap: () => _share(context, note),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: topic?.color ?? AppColors.accent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.description_outlined,
                        color: topic == null
                            ? AppColors.onAccent
                            : AppColors.onTopic,
                        size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    button: true,
                    hint: 'Rename',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _renameNote(note),
                      child: Text(note.title, style: display(30)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Property(
                    icon: Icons.grid_view_rounded,
                    name: 'Topic',
                    child: _Tag(topic?.code ?? '', color: topic?.color),
                  ),
                  _Property(
                    icon: Icons.photo_outlined,
                    name: 'Sources',
                    child: Text(
                      '${note.slideCount} slides · ${shortDate(note.createdAt)}',
                    ),
                  ),
                  _Property(
                    icon: Icons.tag,
                    name: 'Tags',
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in note.tags) _Tag(t),
                        GestureDetector(
                          onTap: () => _addTag(context, note),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 3,
                              horizontal: 4,
                            ),
                            child: Text(
                              '+ Add',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _Property(
                    icon: Icons.schedule,
                    name: 'Status',
                    child: _Tag(note.status.label),
                  ),
                  const SizedBox(height: 8),
                  _ViewTabs(
                    index: _tab,
                    labels: [
                      'Note',
                      'Slides · ${slides.length}',
                      'Cards · ${note.cards.length}',
                    ],
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: 16),
                  ...switch (_tab) {
                    0 => _noteBody(note, openSource),
                    1 => _slidesBody(slides, note),
                    _ => _cardsBody(note),
                  },
                ],
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: _editingId != null
                  ? _FormatBar(
                      onMark: (m) {
                        _text.toggle(m);
                        _focus.requestFocus();
                      },
                      onDone: () {
                        _commit();
                        FocusScope.of(context).unfocus();
                      },
                    )
                  : _Toolbar(
                      onAdd: () => _chooseNewBlock(note),
                      onUndo: history.$1 > 0 ? () => _lib.undo(note.id) : null,
                      onRedo: history.$2 > 0 ? () => _lib.redo(note.id) : null,
                      onStudy: () =>
                          context.push('/flashcards?note=${note.id}'),
                      onTodo: (what) => ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(what))),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _noteBody(Note note, ValueChanged<SourceRef> openSource) {
    return [
      BlockView(
        block: CalloutBlock(
          id: 'kp',
          kind: CalloutKind.keyPoints,
          lines: note.keyPoints,
        ),
        onSource: openSource,
      ),
      const SizedBox(height: 14),
      for (final (i, section) in note.sections.indexed) ...[
        Semantics(
          button: true,
          expanded: section.expanded,
          child: InkWell(
            onTap: () =>
                ref.read(libraryProvider.notifier).toggleSection(note.id, i),
            onLongPress: () => _renameSection(note, i),
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: section.expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 18,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      section.title,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    section.sourceLabel,
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (section.expanded)
          for (final b in section.blocks)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: b.id == _editingId
                  ? _editor(b)
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: isTextBlock(b)
                          ? () => _startEditing(b)
                          : (b is TableBlock ||
                                b is MathBlock ||
                                b is CodeBlock)
                          ? () => context.push(_editorRoute(note, b)!)
                          : null,
                      onLongPress: () => _blockMenu(note, b),
                      child: BlockView(
                        block: b,
                        onSource: openSource,
                        onEdit: switch (_editorRoute(note, b)) {
                          final String route => () => context.push(route),
                          null => null,
                        },
                      ),
                    ),
            ),
        const SizedBox(height: 4),
      ],
      const SizedBox(height: 12),
      Text(
        'Generated from slide photos; check against the original slides.',
        style: TextStyle(color: AppColors.faint, fontSize: 12),
      ),
    ];
  }

  List<Widget> _slidesBody(List<Slide> slides, Note note) {
    if (note.keep != KeepChoice.slides) {
      return [
        AppCard(
          color: AppColors.fill,
          child: Text(
            note.keep == KeepChoice.textOnly
                ? 'You kept text only for this note, so the slide images are gone. Their words are still searchable.'
                : 'You kept only the note, so its slides were deleted.',
          ),
        ),
      ];
    }
    return [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 4 / 3,
        children: [for (final s in slides) SlideImage(slide: s)],
      ),
    ];
  }

  List<Widget> _cardsBody(Note note) {
    return [
      if (note.cards.isNotEmpty)
        PillButton(
          label: 'Study these ${note.cards.length} cards',
          onTap: () => context.push('/flashcards?note=${note.id}'),
        ),
      const SizedBox(height: 12),
      for (final c in note.cards)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            radius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.question,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(c.answer, style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 6),
                Text(
                  'Slide ${c.slide}',
                  style: TextStyle(color: AppColors.faint, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      if (note.cards.isEmpty)
        Text(
          'No cards yet for this note.',
          style: TextStyle(color: AppColors.muted),
        ),
    ];
  }

  Future<void> _addTag(BuildContext context, Note note) async {
    final controller = TextEditingController();
    final tag = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Add a tag'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'midterm'),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    final clean = tag?.trim().replaceAll('#', '').toLowerCase();
    if (clean != null && clean.isNotEmpty) {
      ref.read(libraryProvider.notifier).addTag(note.id, clean);
    }
  }

  void _share(BuildContext context, Note note) {
    final options = [
      (
        Icons.link,
        'Share a read-only link',
        'Anyone with the link can view. You can revoke it.',
      ),
      (
        Icons.picture_as_pdf_outlined,
        'Export PDF',
        'Charts and diagrams stay sharp',
      ),
      (
        Icons.description_outlined,
        'Export Markdown',
        'Diagrams as Mermaid, charts as tables',
      ),
      (Icons.copy, 'Copy as text', 'Charts become tables'),
    ];
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Share ${note.title}', style: display(20)),
              ),
            ),
            for (final (icon, title, sub) in options)
              ListTile(
                leading: Icon(icon, color: AppColors.accent),
                title: Text(title),
                subtitle: Text(sub, style: TextStyle(color: AppColors.muted)),
                onTap: () {
                  Navigator.pop(sheet);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '$title works once the backend is connected',
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Property extends StatelessWidget {
  const _Property({
    required this.icon,
    required this.name,
    required this.child,
  });

  final IconData icon;
  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Row(
              children: [
                Icon(icon, size: 16, color: AppColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.muted, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 14),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color ?? AppColors.fill,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: color == null ? AppColors.ink : AppColors.onTopic,
        ),
      ),
    );
  }
}

class _ViewTabs extends StatelessWidget {
  const _ViewTabs({
    required this.index,
    required this.labels,
    required this.onChanged,
  });

  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 18),
                child: Semantics(
                  selected: i == index,
                  button: true,
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: i == index
                                ? AppColors.accent
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontWeight: i == index
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: i == index ? AppColors.ink : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Kinds of block you can add by hand.
enum _NewBlock {
  text('Text', Icons.notes),
  bullets('Bulleted list', Icons.format_list_bulleted),
  numbers('Numbered list', Icons.format_list_numbered),
  keyPoint('Key point', Icons.lightbulb_outline),
  quote('Quote', Icons.format_quote),
  table('Table', Icons.table_chart_outlined),
  formula('Formula or chemical equation', Icons.functions),
  code('Code', Icons.code);

  const _NewBlock(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.onAdd,
    required this.onStudy,
    required this.onTodo,
    this.onUndo,
    this.onRedo,
  });

  final VoidCallback onAdd;

  /// Null when there's nothing to undo or redo.
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback onStudy;
  final ValueChanged<String> onTodo;

  @override
  Widget build(BuildContext context) {
    Widget tool(IconData icon, String label, VoidCallback? onTap) => IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(
        icon,
        color: onTap == null ? AppColors.faint : AppColors.ink,
        size: 21,
      ),
    );
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  tool(Icons.add, 'Add a block', onAdd),
                  tool(Icons.undo, 'Undo', onUndo),
                  tool(Icons.redo, 'Redo', onRedo),
                  tool(
                    Icons.mode_comment_outlined,
                    'Comment',
                    () => onTodo('Comments are coming next'),
                  ),
                  tool(
                    Icons.refresh,
                    'Regenerate section',
                    () => onTodo(
                      'Regenerating needs the AI, which we’re choosing later',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          PillButton(label: 'Study', height: 44, expand: false, onTap: onStudy),
        ],
      ),
    );
  }
}

/// Shown while typing: bold, italic, highlight, and Done.
class _FormatBar extends StatelessWidget {
  const _FormatBar({required this.onMark, required this.onDone});

  final ValueChanged<Mark> onMark;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    Widget mark(Mark m, String tip, Widget icon) =>
        IconButton(tooltip: tip, onPressed: () => onMark(m), icon: icon);
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accent),
      ),
      child: Row(
        children: [
          mark(
            Mark.bold,
            'Bold',
            Icon(Icons.format_bold, color: AppColors.ink),
          ),
          mark(
            Mark.italic,
            'Italic',
            Icon(Icons.format_italic, color: AppColors.ink),
          ),
          mark(
            Mark.highlight,
            'Highlight',
            Icon(Icons.border_color_outlined, color: AppColors.ink, size: 20),
          ),
          const Spacer(),
          PillButton(label: 'Done', height: 44, expand: false, onTap: onDone),
        ],
      ),
    );
  }
}

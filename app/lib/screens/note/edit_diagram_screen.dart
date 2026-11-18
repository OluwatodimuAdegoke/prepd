import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/blocks/diagram_view.dart';
import '../../widgets/common.dart';

/// Edit a rebuilt diagram: layout preset, node labels, links. A visual
/// drag-and-connect canvas replaces the node list in a later step.
class EditDiagramScreen extends ConsumerStatefulWidget {
  const EditDiagramScreen({
    super.key,
    required this.noteId,
    required this.blockId,
  });

  final String noteId;
  final String blockId;

  @override
  ConsumerState<EditDiagramScreen> createState() => _EditDiagramScreenState();
}

class _EditDiagramScreenState extends ConsumerState<EditDiagramScreen> {
  DiagramBlock? _d;
  bool _textMode = false;
  int _counter = 0;

  @override
  void initState() {
    super.initState();
    final note = ref.read(libraryProvider).note(widget.noteId);
    _d = note?.blocks
        .whereType<DiagramBlock>()
        .where((b) => b.id == widget.blockId)
        .firstOrNull;
  }

  void _set(DiagramBlock d) => setState(() => _d = d);

  Future<void> _rename(DiagramNode node) async {
    final controller = TextEditingController(text: node.label);
    final label = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Node label'),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (label == null || label.trim().isEmpty) return;
    final d = _d!;
    _set(
      d.copyWith(
        nodes: [
          for (final n in d.nodes)
            n.id == node.id ? n.copyWith(label: label.trim()) : n,
        ],
      ),
    );
  }

  void _addNode() {
    final d = _d!;
    final id = 'new${_counter++}';
    final last = d.nodes.isEmpty ? null : d.nodes.last;
    _set(
      d.copyWith(
        nodes: [...d.nodes, DiagramNode(id, 'New step')],
        edges: [...d.edges, if (last != null) DiagramEdge(last.id, id)],
      ),
    );
  }

  void _deleteNode(DiagramNode node) {
    final d = _d!;
    _set(
      d.copyWith(
        nodes: d.nodes.where((n) => n.id != node.id).toList(),
        edges: d.edges
            .where((e) => e.from != node.id && e.to != node.id)
            .toList(),
      ),
    );
  }

  Future<void> _addLink() async {
    final d = _d!;
    if (d.nodes.length < 2) return;
    String from = d.nodes.first.id, to = d.nodes[1].id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text('Connect two nodes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: from,
                decoration: const InputDecoration(labelText: 'From'),
                items: [
                  for (final n in d.nodes)
                    DropdownMenuItem(value: n.id, child: Text(n.label)),
                ],
                onChanged: (v) => setLocal(() => from = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: to,
                decoration: const InputDecoration(labelText: 'To'),
                items: [
                  for (final n in d.nodes)
                    DropdownMenuItem(value: n.id, child: Text(n.label)),
                ],
                onChanged: (v) => setLocal(() => to = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Connect'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && from != to) {
      _set(d.copyWith(edges: [...d.edges, DiagramEdge(from, to)]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return const Scaffold(body: Center(child: Text('Diagram not found')));
    }
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back,
                  label: 'Back to note',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    d.title,
                    style: display(20),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                PillButton(
                  label: 'Done',
                  height: 40,
                  expand: false,
                  onTap: () {
                    ref
                        .read(libraryProvider.notifier)
                        .replaceBlock(widget.noteId, d);
                    context.pop();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Visual')),
                ButtonSegment(value: true, label: Text('Text outline')),
              ],
              selected: {_textMode},
              onSelectionChanged: (s) => setState(() => _textMode = s.first),
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.ink,
                selectedForegroundColor: AppColors.ground,
                foregroundColor: AppColors.ink,
                side: BorderSide(color: AppColors.border),
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              child: _textMode
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, n) in d.nodes.indexed)
                          Text(
                            '${i + 1}. ${n.label}',
                            style: const TextStyle(height: 1.6),
                          ),
                        const SizedBox(height: 8),
                        for (final line in d.outline)
                          Text(
                            line,
                            style: TextStyle(
                              color: AppColors.muted,
                              height: 1.6,
                            ),
                          ),
                      ],
                    )
                  : DiagramView(diagram: d),
            ),
            const SizedBox(height: 16),
            const SectionLabel('Layout'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in DiagramPreset.values)
                  ChoiceChip(
                    label: Text(p.label),
                    selected: d.preset == p,
                    showCheckmark: false,
                    onSelected: (_) => _set(d.copyWith(preset: p)),
                    selectedColor: AppColors.ink,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      color: d.preset == p ? AppColors.ground : AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(color: AppColors.border),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const SectionLabel('Nodes'),
            const SizedBox(height: 8),
            for (final n in d.nodes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  onTap: () => _rename(n),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: n.emphasis ? 'Remove highlight' : 'Highlight',
                        onPressed: () => _set(
                          d.copyWith(
                            nodes: [
                              for (final x in d.nodes)
                                x.id == n.id
                                    ? x.copyWith(emphasis: !x.emphasis)
                                    : x,
                            ],
                          ),
                        ),
                        icon: Icon(
                          n.emphasis ? Icons.star : Icons.star_border,
                          color: AppColors.accent,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete node',
                        onPressed: d.nodes.length > 1
                            ? () => _deleteNode(n)
                            : null,
                        icon: Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: 'Node',
                    icon: Icons.add,
                    style: PillStyle.surface,
                    height: 48,
                    onTap: _addNode,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PillButton(
                    label: 'Connect',
                    icon: Icons.trending_flat,
                    style: PillStyle.surface,
                    height: 48,
                    onTap: _addLink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'From slide ${d.sources.isEmpty ? '?' : d.sources.first.slide} · '
              '${d.nodes.length} nodes, ${d.edges.length} links',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

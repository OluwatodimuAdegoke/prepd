import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

enum _Kind { note, table, diagram }

class _Hit {
  _Hit(this.kind, this.note, this.title, this.snippet);
  final _Kind kind;
  final Note note;
  final String title;
  final String snippet;
}

/// Search across notes, table cells and diagram nodes. Works offline.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _query = TextEditingController();
  _Kind? _filter;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<_Hit> _search(LibraryState lib, String q) {
    if (q.length < 2) return [];
    final needle = q.toLowerCase();
    bool has(String s) => s.toLowerCase().contains(needle);
    final hits = <_Hit>[];
    for (final n in lib.notes) {
      final texts = <String>[
        n.title,
        ...n.keyPoints,
        for (final b in n.blocks)
          ...switch (b) {
            ParagraphBlock() => [b.text],
            ListBlock() => b.items,
            CalloutBlock() => b.lines,
            CodeBlock() => [b.code],
            LabeledImageBlock() => b.pins.map((p) => p.label),
            _ => <String>[],
          },
      ];
      final match = texts.where(has).firstOrNull;
      if (match != null) hits.add(_Hit(_Kind.note, n, n.title, match));
      for (final t in n.blocks.whereType<TableBlock>()) {
        final cells = [...t.header, for (final r in t.rows) ...r];
        final w = cells.where(has).firstOrNull;
        if (w != null) hits.add(_Hit(_Kind.table, n, w, n.title));
      }
      for (final d in n.blocks.whereType<DiagramBlock>()) {
        final w = [
          d.title,
          ...d.nodes.map((x) => x.label),
        ].where(has).firstOrNull;
        if (w != null) {
          hits.add(_Hit(_Kind.diagram, n, d.title, '$w · ${n.title}'));
        }
      }
    }
    return hits;
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final q = _query.text.trim();
    final all = _search(lib, q);
    final shown = _filter == null
        ? all
        : all.where((h) => h.kind == _filter).toList();
    int count(_Kind k) => all.where((h) => h.kind == k).length;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search, color: AppColors.muted),
                      hintText: 'Search notes, tables, diagrams',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.pop(),
                  child: Text('Cancel', style: TextStyle(color: AppColors.ink)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final (k, label) in [
                  (null, 'All · ${all.length}'),
                  (_Kind.note, 'Notes · ${count(_Kind.note)}'),
                  (_Kind.table, 'Tables · ${count(_Kind.table)}'),
                  (_Kind.diagram, 'Diagrams · ${count(_Kind.diagram)}'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter == k,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = k),
                    selectedColor: AppColors.ink,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      color: _filter == k ? AppColors.ground : AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(color: AppColors.border),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (q.length < 2)
              Text(
                'Type at least two letters. Search works offline.',
                style: TextStyle(color: AppColors.muted),
              )
            else if (shown.isEmpty)
              Text(
                'Nothing matches “$q”.',
                style: TextStyle(color: AppColors.muted),
              ),
            for (final h in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  radius: 16,
                  padding: const EdgeInsets.all(14),
                  onTap: () => context.push('/note/${h.note.id}'),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        switch (h.kind) {
                          _Kind.note => Icons.description_outlined,
                          _Kind.table => Icons.table_chart_outlined,
                          _Kind.diagram => Icons.account_tree_outlined,
                        },
                        color: AppColors.accent,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            _Highlighted(h.snippet, q),
                            const SizedBox(height: 3),
                            Text(
                              '${lib.topic(h.note.topicId)?.code ?? ''} · ${shortDate(h.note.createdAt)}',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Highlighted extends StatelessWidget {
  const _Highlighted(this.text, this.query);
  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final at = text.toLowerCase().indexOf(query.toLowerCase());
    final base = TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.ink);
    if (at < 0) {
      return Text(
        text,
        style: base,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, at)),
          TextSpan(
            text: text.substring(at, at + query.length),
            style: TextStyle(
              backgroundColor: AppColors.fill,
              color: AppColors.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: text.substring(at + query.length)),
        ],
      ),
      style: base,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

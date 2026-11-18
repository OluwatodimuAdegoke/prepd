import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/library_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Asks where slides should go: an existing topic, Unsorted, or a new topic
/// made right here. Returns the topic id, or null if dismissed.
Future<String?> pickTopic(
  BuildContext context,
  WidgetRef ref, {
  String? current,
  String? exclude,
  String title = 'Which topic?',
  bool allowInbox = true,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      builder: (context, scroll) {
        final topics = ref
            .read(libraryProvider)
            .topics
            .where((t) => t.id != exclude && !t.isInbox)
            .toList();
        Widget tile(Topic t) => ListTile(
          leading: TopicBadge(topic: t, size: 36),
          title: Text(t.code),
          subtitle: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: t.id == current
              ? Icon(Icons.check, color: AppColors.accentText)
              : null,
          onTap: () => Navigator.pop(sheet, t.id),
        );
        return ListView(
          controller: scroll,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(title, style: display(22)),
            ),
            ListTile(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.add, color: AppColors.onAccent),
              ),
              title: const Text(
                'New topic',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Name it here and keep going'),
              onTap: () async {
                final id = await _newTopic(sheet, ref);
                if (id != null && sheet.mounted) Navigator.pop(sheet, id);
              },
            ),
            if (allowInbox && exclude != Topic.inboxId)
              ListTile(
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.inbox_outlined, color: AppColors.muted),
                ),
                title: const Text('Unsorted'),
                subtitle: const Text('Decide later'),
                trailing: current == Topic.inboxId
                    ? Icon(Icons.check, color: AppColors.accentText)
                    : null,
                onTap: () => Navigator.pop(sheet, Topic.inboxId),
              ),
            const Divider(),
            for (final t in topics) tile(t),
            const SizedBox(height: 16),
          ],
        );
      },
    ),
  );
}

/// A small form for a new topic: short name required, full name optional.
Future<String?> _newTopic(BuildContext context, WidgetRef ref) async {
  final code = TextEditingController();
  final name = TextEditingController();
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('New topic'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: code,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Short name',
                hintText: 'BIO 220',
                errorText: error,
              ),
              onChanged: (_) => setLocal(() => error = null),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Full name (optional)',
                hintText: 'Cell Biology',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (code.text.trim().isEmpty) {
                setLocal(() => error = 'Enter a short name');
                return;
              }
              Navigator.pop(dialog, true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    ),
  );
  final short = code.text.trim();
  final full = name.text.trim();
  code.dispose();
  name.dispose();
  if (ok != true) return null;
  final count = ref.read(libraryProvider).topics.length;
  final topic = ref
      .read(libraryProvider.notifier)
      .addTopic(short, full.isEmpty ? short : full, nextTopicColor(count));
  return topic.id;
}

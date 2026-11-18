import 'package:flutter/material.dart';

import '../../models/planner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Every topic, plus smart lists and tags that gather notes across topics.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String? _tag;

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final weekAgo = DateTime.now().plusDays(-(7));
    final smart = [
      (
        '${lib.dueCards.length}',
        'Cards due today',
        true,
        () => context.push('/flashcards'),
      ),
      ('${lib.totalWaiting}', 'Slides not in a note', true, null),
      (
        '${lib.notes.where((n) => n.createdAt.isAfter(weekAgo)).length}',
        'This week',
        false,
        null,
      ),
      (
        '${lib.notes.where((n) => n.tableCount > 0).length}',
        'Has tables',
        false,
        null,
      ),
    ];
    final tags = lib.tagCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final tagged = _tag == null
        ? <Note>[]
        : lib.notes.where((n) => n.tags.contains(_tag)).toList();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back,
                  label: 'Back',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('All notes', style: display(28)),
                  ),
                ),
                PillButton(
                  label: '+ Add course',
                  style: PillStyle.outline,
                  height: 40,
                  expand: false,
                  onTap: () => context.push('/course/add'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => context.push('/search'),
              child: AbsorbPointer(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search, color: AppColors.muted),
                    hintText: 'Search notes and slides',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const SectionLabel('Smart lists'),
            const SizedBox(height: 10),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: smart.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final (count, name, hot, onTap) = smart[i];
                  return SizedBox(
                    width: 118,
                    child: AppCard(
                      radius: 18,
                      padding: const EdgeInsets.all(12),
                      onTap: onTap,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            count,
                            style: display(
                              24,
                              color: hot ? AppColors.accent : AppColors.ink,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            const SectionLabel('Tags'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tags)
                  FilterChip(
                    selected: _tag == t.key,
                    onSelected: (on) =>
                        setState(() => _tag = on ? t.key : null),
                    showCheckmark: false,
                    backgroundColor: AppColors.surface,
                    selectedColor: AppColors.accent,
                    side: BorderSide(color: AppColors.border),
                    shape: const StadiumBorder(),
                    label: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '#',
                            style: TextStyle(
                              color: _tag == t.key
                                  ? AppColors.onAccent
                                  : AppColors.accent,
                            ),
                          ),
                          TextSpan(text: t.key),
                          TextSpan(
                            text: '  ${t.value}',
                            style: TextStyle(
                              color: _tag == t.key
                                  ? AppColors.onAccent
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    labelStyle: TextStyle(
                      color: _tag == t.key ? AppColors.onAccent : AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (_tag != null) ...[
              const SizedBox(height: 12),
              for (final n in tagged)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    radius: 16,
                    padding: const EdgeInsets.all(14),
                    onTap: () => context.push('/note/${n.id}'),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${n.title}  ·  ${lib.topic(n.topicId)?.code ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(Icons.chevron_right, color: AppColors.muted),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 18),
            const SectionLabel('Courses'),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [
                for (final t in [
                  // Unsorted first, and only when it holds something.
                  ...lib.topics.where(
                    (t) => t.isInbox && lib.waitingFor(t.id).isNotEmpty,
                  ),
                  ...lib.topics.where((t) => !t.isInbox),
                ])
                  _TopicTile(
                    topic: t,
                    notes: lib.notesFor(t.id).length,
                    waiting: lib.waitingFor(t.id).length,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.topic,
    required this.notes,
    required this.waiting,
  });

  final Topic topic;
  final int notes;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/topic/${topic.id}'),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TopicBadge(topic: topic, size: 42),
              const Spacer(),
              Text(
                topic.code,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              Text(
                '${topic.name} · $notes notes',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
          ),
          if (waiting > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$waiting new',
                  style: TextStyle(
                    color: AppColors.onAccent,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/main_shell.dart';

/// The Flashcards tab of Study: cards due today, one-page summaries, and
/// progress by course.
class FlashcardsOverview extends ConsumerWidget {
  const FlashcardsOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final due = lib.dueCards;
    final dueTopics = {
      for (final n in lib.notes)
        if (n.cards.any((c) => c.due)) lib.topic(n.topicId)?.code ?? '',
    }.where((s) => s.isNotEmpty).toList();

    return SafeArea(
      top: false,
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, navClearance),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DUE TODAY',
                  style: TextStyle(
                    color: AppColors.onAccent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${due.length} cards',
                  style: display(40, color: AppColors.onAccent),
                ),
                Text(
                  due.isEmpty
                      ? 'Nothing due. Nice work.'
                      : '${dueTopics.join(' and ')} · about ${(due.length / 3).ceil()} min',
                  style: TextStyle(
                    color: AppColors.onAccent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),
                if (due.isNotEmpty)
                  SizedBox(
                    height: 50,
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ground,
                        foregroundColor: AppColors.ink,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => context.push('/flashcards'),
                      child: const Text(
                        'Start review',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Summaries'),
          const SizedBox(height: 10),
          for (final t in lib.topics.where(
            (t) => lib.notesFor(t.id).isNotEmpty,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                radius: 16,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: () => _summary(context, ref, t.id),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.fill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.description_outlined,
                        color: AppColors.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.code} exam sheet',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'One page · ${lib.notesFor(t.id).length} notes',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: AppColors.muted),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          const SectionLabel('By topic'),
          const SizedBox(height: 10),
          for (final t in lib.topics)
            () {
              final cards = [for (final n in lib.notesFor(t.id)) ...n.cards];
              if (cards.isEmpty) return const SizedBox();
              final learned = cards.where((c) => !c.due).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${t.code} · ${t.name}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          '$learned of ${cards.length} learned',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: learned / cards.length,
                        minHeight: 8,
                        color: t.color,
                        backgroundColor: AppColors.border,
                        semanticsLabel: '${t.code} cards learned',
                      ),
                    ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }

  void _summary(BuildContext context, WidgetRef ref, String topicId) {
    final lib = ref.read(libraryProvider);
    final topic = lib.topic(topicId)!;
    final notes = lib.notesFor(topicId);
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text('${topic.code} exam sheet', style: display(24)),
            const SizedBox(height: 4),
            Text(
              'Every key point, one page.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            for (final n in notes) ...[
              Text(
                n.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 6),
              for (final k in n.keyPoints)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $k', style: const TextStyle(height: 1.45)),
                ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

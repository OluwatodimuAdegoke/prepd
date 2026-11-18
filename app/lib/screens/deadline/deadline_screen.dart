import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/duration_dialog.dart';
import '../../widgets/prepd_ui.dart';

/// One deadline: days left, its share of the grade, when and where, where
/// it came from, reminders, and a way into focus for it.
class DeadlineScreen extends ConsumerWidget {
  const DeadlineScreen({super.key, required this.deadlineId});

  final String deadlineId;

  static const reminderOptions = [
    (Duration(days: 7), '1 week before'),
    (Duration(days: 3), '3 days before'),
    (Duration(days: 1), '1 day before'),
    (Duration(hours: 2), '2 hours before'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final d = ref.watch(plannerProvider.select((p) => p.deadline(deadlineId)));
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This deadline was deleted.')),
      );
    }
    final topic = ref.watch(libraryProvider.select((l) => l.topic(d.topicId)));
    final notes = ref.watch(
      libraryProvider.select((l) => l.notesFor(d.topicId).length),
    );
    final days = d.due == null ? null : daysBetween(now, d.due!);
    final facts = <(String, String)>[
      (
        'When',
        d.due == null
            ? 'Date TBA'
            : '${dayLabel(d.due!)} · ${hm(d.due!)}${d.endsAt == null ? '' : ' to ${hm(d.endsAt!)}'}',
      ),
      if (d.room.isNotEmpty) ('Where', d.room),
      if (d.source.isNotEmpty) ('From', d.source),
      if (d.notes.isNotEmpty) ('Notes', d.notes),
    ];
    final planner = ref.read(plannerProvider.notifier);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 120),
          children: [
            Row(
              children: [
                SquareIconButton(
                  icon: Icons.arrow_back_rounded,
                  label: 'Back',
                  onTap: () => context.pop(),
                ),
                const Spacer(),
                SoftCard(
                  radius: 16,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  onTap: () => context.push('/deadline/${d.id}/edit'),
                  child: Text('Edit', style: heading(14.5)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TypeTile(type: d.type, size: 60),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          d.type.label.toUpperCase(),
                          if (topic != null) topic.code,
                        ].join(' · '),
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      Semantics(
                        header: true,
                        child: Text(d.title, style: heading(30)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (d.needsCheck) ...[
              const SizedBox(height: 14),
              SoftCard(
                outline: const Color(0xFFF2C26B),
                child: Text(
                  'The syllabus was vague about this one. Check the date and weight.',
                  style: TextStyle(color: AppColors.ink, height: 1.4),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SoftCard(
                    color: d.done ? null : AppColors.accent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.done
                              ? 'Done'
                              : days == null
                              ? 'TBA'
                              : days < 0
                              ? 'Overdue'
                              : days == 0
                              ? 'Today'
                              : '$days day${days == 1 ? '' : 's'}',
                          style: heading(
                            32,
                            color: d.done ? null : AppColors.onAccent,
                          ),
                        ),
                        Text(
                          d.due == null
                              ? 'no date yet'
                              : 'until ${dayLabel(d.due!)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: d.done
                                ? AppColors.muted
                                : AppColors.onAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.weight == null
                              ? '–'
                              : '${percentLabel(d.weight!)}%',
                          style: heading(32),
                        ),
                        Text(
                          'of your grade',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < facts.length; i++)
                    Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        border: i == facts.length - 1
                            ? null
                            : Border(
                                bottom: BorderSide(color: AppColors.border),
                              ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            facts[i].$1,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              facts[i].$2,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('Remind me', style: heading(19)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in d.reminders)
                  if (!reminderOptions.any((o) => o.$1 == r))
                    ToggleChip(
                      label: beforeLabel(r),
                      selected: true,
                      onTap: () => planner.updateDeadline(
                        d.copyWith(
                          reminders: [
                            for (final x in d.reminders)
                              if (x != r) x,
                          ],
                        ),
                      ),
                    ),
                ToggleChip(
                  label: '+ Custom',
                  selected: false,
                  onTap: () async {
                    final r = await askDuration(
                      context,
                      title: 'Remind me how long before?',
                      action: 'Add',
                      initialUnit: TimeUnit.hours,
                    );
                    if (r == null || d.reminders.contains(r)) return;
                    planner.updateDeadline(
                      d.copyWith(reminders: [...d.reminders, r]),
                    );
                  },
                ),
                for (final (dur, label) in reminderOptions)
                  ToggleChip(
                    label: label,
                    selected: d.reminders.contains(dur),
                    onTap: () => planner.updateDeadline(
                      d.copyWith(
                        reminders: d.reminders.contains(dur)
                            ? [
                                for (final r in d.reminders)
                                  if (r != dur) r,
                              ]
                            : [...d.reminders, dur],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SoftCard(
              onTap: () => context.push('/course/${d.topicId}'),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const TypeTile(type: ItemType.reading, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$notes note${notes == 1 ? '' : 's'} for this course',
                          style: heading(15),
                        ),
                        Text(
                          'Exam prep plans come in v1.1',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        child: Row(
          children: [
            BigButton(
              label: d.done ? 'Not done' : 'Mark done',
              primary: false,
              expand: false,
              onTap: () => planner.toggleDone(d.id),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BigButton(
                label: 'Start a focus session',
                onTap: () => context.go('/study?deadline=${d.id}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

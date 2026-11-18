import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../models/planner.dart';
import '../providers/library_provider.dart';
import '../providers/planner_provider.dart';
import '../theme/app_colors.dart';
import 'prepd_ui.dart';

/// A day's plan as a timeline: classes, focus sessions and deadlines, each
/// on a card with its type tile. Done items are dimmed; the line is solid
/// coral up to now and dashed after.
class PlanTimeline extends ConsumerWidget {
  const PlanTimeline({
    super.key,
    required this.entries,
    required this.now,
    this.details = false,
  });

  final List<PlanEntry> entries;
  final DateTime now;

  /// Show "Room · Until" rows (Calendar) instead of one subtitle (Today).
  final bool details;

  RailState _state(PlanEntry e) {
    final end = e.end ?? e.time;
    if (end.isBefore(now)) return RailState.done;
    if (!e.time.isAfter(now)) return RailState.now;
    return RailState.future;
  }

  void _open(BuildContext context, PlanEntry e) {
    if (e.deadlineId != null) {
      context.push('/deadline/${e.deadlineId}');
    } else if (e.type == ItemType.focus) {
      context.go('/study');
    } else if (e.topicId != null) {
      context.push('/course/${e.topicId}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) {
      return SoftCard(
        child: Row(
          children: [
            const TypeTile(type: ItemType.task),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Nothing planned. Add a deadline or a focus session with +.',
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
            ),
          ],
        ),
      );
    }
    final lib = ref.watch(libraryProvider);
    return Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == entries.length - 1 ? 0 : 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TimelineRail(
                    state: _state(entries[i]),
                    first: i == 0,
                    last: i == entries.length - 1,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Opacity(
                      opacity: _state(entries[i]) == RailState.done ? 0.6 : 1,
                      child: _EntryCard(
                        entry: entries[i],
                        details: details,
                        courseName: entries[i].topicId == null
                            ? null
                            : lib.topic(entries[i].topicId!)?.name,
                        onTap: () => _open(context, entries[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.details,
    required this.onTap,
    this.courseName,
  });

  final PlanEntry entry;
  final bool details;
  final String? courseName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final rows = <(String, String)>[
      if (e.type == ItemType.classSession) ...[
        if (e.room.isNotEmpty) ('Room', e.room),
        if (e.end != null) ('Until', hm(e.end!)),
      ] else if (e.type == ItemType.focus)
        ('Focus', e.subtitle.replaceFirst('Focus · ', ''))
      else ...[
        ('Due', e.subtitle.replaceFirst(RegExp(r'^(Due|Exam) · '), '')),
        if (e.room.isNotEmpty) ('Room', e.room),
      ],
    ];
    return SoftCard(
      onTap: onTap,
      semanticLabel: '${hm(e.time)}, ${e.title}, ${e.subtitle}',
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TypeTile(type: e.type),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        e.type == ItemType.classSession && courseName != null
                            ? '${e.title} · $courseName'
                            : e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: heading(15.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      hm(e.time),
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (!details)
                  Text(
                    e.subtitle,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  )
                else
                  for (final (k, v) in rows)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          Text(
                            k,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13.5,
                            ),
                          ),
                          const Spacer(),
                          Flexible(
                            flex: 4,
                            child: Text(
                              v,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A deadline on a card: tick circle, type tile, title, course and weight,
/// and when it's due.
class DeadlineCard extends ConsumerWidget {
  const DeadlineCard({
    super.key,
    required this.deadline,
    required this.now,
    this.showCourse = true,
  });

  final Deadline deadline;
  final DateTime now;
  final bool showCourse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = deadline;
    final topic = ref.watch(libraryProvider.select((l) => l.topic(d.topicId)));
    final meta = [
      if (showCourse && topic != null) topic.code,
      d.type.label,
      if (d.weight != null) '${percentLabel(d.weight!)}%',
    ].join(' · ');
    final when = d.due == null ? 'Date TBA' : whenLabel(d.due!, now);
    final urgent =
        d.due != null && !d.done && d.due!.difference(now).inHours < 24;
    return SoftCard(
      onTap: () => context.push('/deadline/${d.id}'),
      outline: d.needsCheck ? const Color(0xFFF2C26B) : null,
      padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
      child: Row(
        children: [
          IconButton(
            tooltip: d.done
                ? 'Mark ${d.title} not done'
                : 'Mark ${d.title} done',
            onPressed: () =>
                ref.read(plannerProvider.notifier).toggleDone(d.id),
            icon: Icon(
              d.done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: d.done ? AppColors.accent : AppColors.faint,
              size: 26,
            ),
          ),
          TypeTile(type: d.type, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: heading(15).copyWith(
                    decoration: d.done ? TextDecoration.lineThrough : null,
                    color: d.done ? AppColors.muted : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            d.done ? 'Done' : when,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: d.needsCheck
                  ? const Color(0xFFF2C26B)
                  : (urgent ? AppColors.accentText : AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// The course's short code, or "Course" if it was deleted.
String Function(String) codeLookup(LibraryState lib) =>
    (id) => lib.topic(id)?.code ?? 'Course';

/// Topics that are courses (not Unsorted, not talks).
List<Topic> courseTopics(LibraryState lib) => [
  for (final t in lib.topics)
    if (!t.isInbox && t.kind == TopicKind.classTopic) t,
];

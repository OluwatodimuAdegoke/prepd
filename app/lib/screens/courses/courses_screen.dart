import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/main_shell.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/prepd_ui.dart';
import '../today/today_screen.dart';

/// Your courses this term: each with its next class and what's due next.
/// Unsorted slides, talks and all notes sit below.
class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final term = plan.term;
    // The chosen term's courses, plus any not given a term yet.
    final courses = [
      for (final t in courseTopics(lib))
        if (term == null ||
            (plan.course(t.id)?.termId ?? '').isEmpty ||
            plan.course(t.id)!.termId == term.id)
          t,
    ];
    final talks = [
      for (final t in lib.topics)
        if (t.kind == TopicKind.talk) t,
    ];
    final inbox = lib.topic(Topic.inboxId);
    final unsorted = lib.slidesFor(Topic.inboxId).length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, navClearance),
          children: [
            Row(
              children: [
                Flexible(
                  child: SoftCard(
                    radius: 16,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    onTap: () => context.push(
                      term == null ? '/term?next=course' : '/terms',
                    ),
                    semanticLabel: 'Term: ${term?.name ?? 'set up'}',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            term?.name ?? 'Set up term',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: heading(14.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 18,
                          color: AppColors.ink,
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                HeaderCapsule(
                  actions: [
                    CapsuleAction(
                      icon: Icons.grid_view_rounded,
                      label: 'All notes',
                      onTap: () => context.push('/library'),
                    ),
                    CapsuleAction(
                      icon: Icons.search_rounded,
                      label: 'Search',
                      onTap: () => context.push('/search'),
                    ),
                  ],
                  addKey: const ValueKey('add-course'),
                  addLabel: 'Add a course',
                  onAdd: () => context.push('/course/add'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Your courses\n'),
                    TextSpan(
                      text: term == null
                          ? 'no term yet'
                          : 'week ${term.weekOf(now).clamp(1, term.weekCount)} of ${term.weekCount}',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
                style: heading(32),
              ),
            ),
            const SizedBox(height: 18),
            if (term == null)
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: SetUpTermCard(),
              ),
            for (final t in courses)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _CourseCard(topic: t, now: now),
              ),
            if (inbox != null && unsorted > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _DashedCard(
                  title: 'Unsorted',
                  subtitle:
                      '$unsorted slide${unsorted == 1 ? '' : 's'} snapped outside class time',
                  action: 'Sort',
                  onTap: () => context.push('/topic/${Topic.inboxId}'),
                ),
              ),
            for (final t in talks)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  onTap: () => context.push('/topic/${t.id}'),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CourseTile(topic: t, size: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.name, style: heading(15.5)),
                            Text(
                              'Talk · ${lib.notesFor(t.id).length} notes',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            BigButton(
              label: 'Add a course',
              icon: Icons.add_rounded,
              primary: false,
              onTap: () => context.push('/course/add'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends ConsumerWidget {
  const _CourseCard({required this.topic, required this.now});

  final Topic topic;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(plannerProvider);
    final next = _nextClassOf(plan, topic.id, now);
    final due = [
      for (final d in plan.deadlinesFor(topic.id))
        if (!d.done && d.due != null && d.due!.isAfter(now)) d,
    ];
    final first = due.isEmpty ? null : due.first;
    final urgent =
        first != null &&
        first.due!.difference(now).inDays < 7 &&
        (first.type == ItemType.exam ||
            first.due!.difference(now).inHours < 24);
    return SoftCard(
      onTap: () => context.push('/course/${topic.id}'),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CourseTile(topic: topic, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(topic.code, style: heading(16))),
                    if (first != null)
                      Text(
                        _dueLabel(first.title, first.type, first.due!, now),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: urgent
                              ? AppColors.accentText
                              : AppColors.muted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  topic.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                if (next != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    next,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _dueLabel(
    String title,
    ItemType type,
    DateTime due,
    DateTime now,
  ) {
    final when = whenLabel(due, now);
    if (type == ItemType.exam) {
      final days = daysBetween(now, due);
      return days <= 1 ? 'Exam $when' : 'Exam in $days days';
    }
    return '1 due ${when.toLowerCase()}';
  }

  static String? _nextClassOf(PlannerState plan, String topicId, DateTime now) {
    for (var i = 0; i < 8; i++) {
      final day = dateOnly(now).plusDays(i);
      for (final (id, m) in plan.classesOn(day)) {
        if (id != topicId || m.endOn(day).isBefore(now)) continue;
        final label = i == 0
            ? 'Today'
            : (i == 1 ? 'Tomorrow' : weekdayShort[day.weekday - 1]);
        return '$label ${hm(m.startOn(day))}${m.room.isEmpty ? '' : ' · ${m.room}'}';
      }
    }
    return null;
  }
}

class _DashedCard extends StatelessWidget {
  const _DashedCard({
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.borderStrong, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: heading(15)),
                    Text(
                      subtitle,
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Text(
                action,
                style: TextStyle(
                  color: AppColors.accentText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

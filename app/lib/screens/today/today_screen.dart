import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/coming_up.dart';
import '../../widgets/main_shell.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/prepd_ui.dart';

/// Home. Opens on today: what's due, the day's plan as a timeline (classes,
/// focus, deadlines), the next exam, and slides or cards waiting.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final user = ref.watch(currentUserProvider).value;
    final name = firstName(user);
    final codeOf = codeLookup(lib);
    bool known(String topicId) => lib.topic(topicId) != null;

    final today = plan
        .planFor(now, codeOf)
        .where((e) => e.topicId == null || known(e.topicId!))
        .toList();
    final dueToday = plan
        .dueWithin(now, 0)
        .where((d) => known(d.topicId))
        .length;
    final soon = [
      ...plan.overdue.where((d) => known(d.topicId)),
      ...plan
          .dueWithin(now, 7)
          .where((d) => known(d.topicId) && d.due!.isAfter(now)),
    ];
    final tba = plan.deadlines
        .where((d) => d.tba && !d.done && known(d.topicId))
        .toList();
    final exams = plan.upcomingExams(now).where((d) => known(d.topicId));
    final exam = exams.isEmpty ? null : exams.first;
    final courses = courseTopics(lib);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, navClearance),
          children: [
            Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Profile and settings',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => context.go('/settings'),
                    child: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                        boxShadow: AppColors.softShadow,
                      ),
                      child: Text(
                        name == 'there' ? '?' : name[0].toUpperCase(),
                        style: heading(18, color: AppColors.onAccent),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                HeaderCapsule(
                  actions: [
                    CapsuleAction(
                      key: const ValueKey('bell'),
                      icon: Icons.notifications_none_rounded,
                      label: 'Coming up',
                      badge: dueToday > 0,
                      onTap: () => showComingUp(context, ref),
                    ),
                  ],
                  addKey: const ValueKey('quick-add'),
                  addLabel: 'Add',
                  onAdd: () => showQuickAdd(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                'Hey $name,\n${switch (dueToday) {
                  0 => 'nothing due today',
                  1 => '1 thing due today',
                  _ => '$dueToday things due today',
                }}',
                style: heading(32),
              ),
            ),
            if (plan.term == null) ...[
              const SizedBox(height: 20),
              const SetUpTermCard(),
            ],
            const SizedBox(height: 20),
            SoftCard(
              onTap: () => context.push('/search'),
              semanticLabel: 'Search notes and deadlines',
              padding: EdgeInsets.zero,
              radius: 20,
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        'Search notes, deadlines…',
                        style: TextStyle(color: AppColors.faint, fontSize: 15),
                      ),
                    ),
                    Container(width: 1, color: AppColors.border),
                    SizedBox(
                      width: 60,
                      child: Icon(Icons.search_rounded, color: AppColors.ink),
                    ),
                  ],
                ),
              ),
            ),
            if (courses.isNotEmpty) ...[
              const SizedBox(height: 18),
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: courses.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => SoftCard(
                    radius: 18,
                    onTap: () => context.push('/course/${courses[i].id}'),
                    padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                    child: Row(
                      children: [
                        CourseTile(topic: courses[i], size: 40),
                        const SizedBox(width: 10),
                        Text(courses[i].code, style: heading(14.5)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            TextTabs(
              labels: const ['Today’s plan', 'Due soon'],
              selected: _tab,
              onSelect: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 14),
            if (_tab == 0)
              PlanTimeline(entries: today, now: now)
            else ...[
              if (soon.isEmpty && tba.isEmpty)
                SoftCard(
                  child: Text(
                    'Nothing due in the next 7 days.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              for (final d in [...soon, ...tba])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DeadlineCard(deadline: d, now: now),
                ),
            ],
            if (exam != null) ...[
              const SizedBox(height: 18),
              _ExamCard(exam: exam, now: now),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniCard(
                    value: '${lib.notes.length} notes',
                    label: 'in all courses',
                    onTap: () => context.push('/library'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MiniCard(
                    value: '${lib.dueCards.length} cards',
                    label: 'due to review',
                    onTap: () => context.push('/flashcards'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamCard extends ConsumerWidget {
  const _ExamCard({required this.exam, required this.now});

  final Deadline exam;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topic = ref.watch(
      libraryProvider.select((l) => l.topic(exam.topicId)),
    );
    final days = daysBetween(now, exam.due!);
    return SoftCard(
      onTap: () => context.push('/deadline/${exam.id}'),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$days', style: heading(24, color: AppColors.onAccent)),
                Text(
                  days == 1 ? 'DAY' : 'DAYS',
                  style: TextStyle(
                    color: AppColors.onAccent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${topic?.code ?? ''} ${exam.title.toLowerCase()}',
                  style: heading(16),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    dayLabel(exam.due!),
                    if (exam.weight != null)
                      '${percentLabel(exam.weight!)}% of your grade',
                  ].join(' · '),
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.value,
    required this.label,
    required this.onTap,
  });

  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: heading(15)),
          Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// Shown until there's a term: the way into term setup and courses.
class SetUpTermCard extends StatelessWidget {
  const SetUpTermCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      color: AppColors.accent,
      onTap: () => context.push('/term?next=course'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Set up your term',
            style: heading(22, color: AppColors.onAccent),
          ),
          const SizedBox(height: 6),
          Text(
            'Add the term dates, then snap each syllabus: classes, exams and deadlines fill your calendar.',
            style: TextStyle(
              color: AppColors.onAccent,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.onAccent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Start',
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

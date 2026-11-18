import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/prepd_ui.dart';

/// What the syllabus reader found, to check before anything is saved:
/// course details, class times, grade weights and every dated item. Items
/// the reader was unsure of are outlined in amber. Untick what you don't
/// want.
///
/// Frontend phase: shows a sample result. The real reader is a server
/// function added in the backend phase (one AI call per syllabus).
class SyllabusReviewScreen extends ConsumerStatefulWidget {
  const SyllabusReviewScreen({super.key});

  @override
  ConsumerState<SyllabusReviewScreen> createState() => _SyllabusReviewState();
}

class _Found {
  _Found(this.deadline);
  Deadline deadline;
  bool keep = true;
}

class _SyllabusReviewState extends ConsumerState<SyllabusReviewScreen> {
  late final List<_Found> _items;
  static const _code = 'PHY 201';
  static const _name = 'Electricity and Magnetism';
  static const _meetings = [
    Meeting(weekday: 1, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
    Meeting(weekday: 3, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
    Meeting(weekday: 5, start: 11 * 60, end: 11 * 60 + 50, room: 'PHYS 140'),
  ];
  static const _weights = [
    GradeWeight('Homework', 20),
    GradeWeight('Labs', 20),
    GradeWeight('Midterms', 30),
    GradeWeight('Final', 30),
  ];

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    DateTime at(int d, int h, [int m = 0]) =>
        DateTime(today.year, today.month, today.day + d, h, m);
    Deadline d(
      String id,
      ItemType type,
      String title,
      DateTime? due, {
      double? weight,
      String room = '',
      bool check = false,
      int page = 2,
    }) => Deadline(
      id: id,
      topicId: '',
      type: type,
      title: title,
      due: due,
      weight: weight,
      room: room,
      needsCheck: check,
      source: 'Syllabus, page $page',
    );
    _items = [
      _Found(
        d(
          'hw9',
          ItemType.assignment,
          'Homework 9: Gauss’s law',
          at(3, 23, 59),
          weight: 2,
        ),
      ),
      _Found(
        d(
          'lab8',
          ItemType.assignment,
          'Lab 8: RC circuits',
          at(5, 17),
          weight: 2.5,
        ),
      ),
      _Found(
        d(
          'mid2',
          ItemType.exam,
          'Midterm 2',
          at(10, 11),
          weight: 15,
          room: 'PHYS 140',
          page: 3,
        ),
      ),
      _Found(
        d('quiz6', ItemType.quiz, 'Quiz 6: magnetic fields', null, check: true),
      ),
      _Found(
        d(
          'proj',
          ItemType.project,
          'Final project: motor build',
          at(20, 23, 59),
          check: true,
          page: 4,
        ),
      ),
      _Found(
        d(
          'final',
          ItemType.exam,
          'Final exam',
          at(28, 8),
          weight: 30,
          room: 'PHYS 110',
          page: 3,
        ),
      ),
    ];
  }

  void _save() {
    final lib = ref.read(libraryProvider.notifier);
    final planner = ref.read(plannerProvider.notifier);
    final plan = ref.read(plannerProvider);
    final count = ref.read(libraryProvider).topics.length;
    final topic = lib.addTopic(_code, _name, nextTopicColor(count));
    final termId = plan.term?.id ?? '';
    planner.setCourse(
      CourseInfo(
        topicId: topic.id,
        termId: termId,
        section: '01',
        instructor: 'Dr. R. Okoro',
        meetings: _meetings,
        weights: _weights,
      ),
    );
    planner.addDeadlines([
      for (final f in _items)
        if (f.keep)
          Deadline(
            id: 'd-${topic.id}-${f.deadline.id}',
            topicId: topic.id,
            type: f.deadline.type,
            title: f.deadline.title,
            due: f.deadline.due,
            room: f.deadline.room,
            weight: f.deadline.weight,
            source: f.deadline.source,
            needsCheck: f.deadline.needsCheck,
          ),
    ]);
    context.go('/courses');
    context.push('/course/${topic.id}');
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final kept = _items.where((f) => f.keep).length;
    final unsure = _items.where((f) => f.keep && f.deadline.needsCheck).length;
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
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Check what we found', style: heading(22)),
                      Text(
                        'Untick anything you don’t want',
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
            const SizedBox(height: 14),
            SoftCard(
              outline: AppColors.border,
              padding: const EdgeInsets.all(12),
              child: Text(
                'Sample result: reading real syllabi arrives with the backend. Saving adds this sample course.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 14),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.topicColors[5],
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'PHY',
                          style: TextStyle(
                            color: AppColors.onTopic,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$_code · $_name', style: heading(16)),
                            Text(
                              'Section 01 · Dr. R. Okoro',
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'Class',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Mon, Wed, Fri · 11:00 · PHYS 140',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _WeightsLine(weights: _weights),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text('${_items.length} deadlines', style: heading(19)),
                ),
                if (unsure > 0)
                  Text(
                    '$unsure to check',
                    style: const TextStyle(
                      color: Color(0xFFF2C26B),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (final f in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  outline: f.keep && f.deadline.needsCheck
                      ? const Color(0xFFF2C26B)
                      : null,
                  padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
                  onTap: () => setState(() => f.keep = !f.keep),
                  child: Opacity(
                    opacity: f.keep ? 1 : 0.45,
                    child: Row(
                      children: [
                        Checkbox(
                          value: f.keep,
                          onChanged: (v) => setState(() => f.keep = v ?? false),
                        ),
                        TypeTile(type: f.deadline.type, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(f.deadline.title, style: heading(14.5)),
                              Text(
                                f.deadline.due == null
                                    ? 'Date TBA in class · we’ll remind you'
                                    : f.deadline.needsCheck
                                    ? '“Week ${f.deadline.due!.difference(now).inDays ~/ 7 + 1}” · check the day'
                                    : '${dayLabel(f.deadline.due!)} · ${hm(f.deadline.due!)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: f.deadline.needsCheck
                                      ? const Color(0xFFF2C26B)
                                      : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          f.deadline.weight == null
                              ? ''
                              : '${percentLabel(f.deadline.weight!)}%',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        child: BigButton(label: 'Save course + $kept deadlines', onTap: _save),
      ),
    );
  }
}

class _WeightsLine extends StatelessWidget {
  const _WeightsLine({required this.weights});
  final List<GradeWeight> weights;

  static const _colors = [
    Color(0xFFF2C26B),
    Color(0xFFD59BF0),
    Color(0xFFFF8FB3),
    Color(0xFF9FB4FF),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                for (var i = 0; i < weights.length; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    flex: weights[i].percent.round(),
                    child: ColoredBox(color: _colors[i % _colors.length]),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final w in weights)
              Text(
                '${w.label} ${percentLabel(w.percent)}%',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
          ],
        ),
      ],
    );
  }
}

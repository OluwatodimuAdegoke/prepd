import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../services/syllabus_reader.dart';
import '../../widgets/prepd_ui.dart';

/// What the syllabus reader found, to check before anything is saved:
/// course details, class times, grade weights and every dated item. Items
/// the reader was unsure of are outlined in amber. Untick what you don't
/// want. With no [result] (preview), shows a sample.
class SyllabusReviewScreen extends ConsumerStatefulWidget {
  const SyllabusReviewScreen({super.key, this.result});

  final SyllabusResult? result;

  @override
  ConsumerState<SyllabusReviewScreen> createState() => _SyllabusReviewState();
}

class _Found {
  _Found(this.deadline);
  Deadline deadline;
  bool keep = true;
}

class _SyllabusReviewState extends ConsumerState<SyllabusReviewScreen> {
  late final SyllabusResult _r = widget.result ?? sampleSyllabus();
  late final List<_Found> _items = [for (final d in _r.items) _Found(d)];

  /// A short code for the badge and course list, even if the syllabus
  /// had none.
  String get _code {
    if (_r.code.isNotEmpty) return _r.code;
    final words = _r.name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final initials = words.take(3).map((w) => w[0].toUpperCase()).join();
    return initials.isEmpty ? 'COURSE' : initials;
  }

  String get _name => _r.name.isNotEmpty ? _r.name : _code;

  /// "Mon, Wed, Fri · 11:00 · PHYS 140", one line per distinct time.
  String get _classLine {
    final groups = <String, List<int>>{};
    for (final m in _r.meetings) {
      final key = '${m.start}|${m.room}';
      groups.putIfAbsent(key, () => []).add(m.weekday);
    }
    return groups.entries
        .map((e) {
          final parts = e.key.split('|');
          final start = int.parse(parts[0]);
          final days = (e.value..sort())
              .map((d) => weekdayShort[d - 1])
              .join(', ');
          final time =
              '${(start ~/ 60).toString().padLeft(2, '0')}:${(start % 60).toString().padLeft(2, '0')}';
          return [days, time, if (parts[1].isNotEmpty) parts[1]].join(' · ');
        })
        .join('\n');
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
        section: _r.section,
        instructor: _r.instructor,
        meetings: _r.meetings,
        weights: _r.weights,
      ),
    );
    planner.addDeadlines([
      for (final f in _items)
        if (f.keep)
          Deadline(
            id: 'd-${topic.id}-${f.deadline.id}',
            endsAt: f.deadline.endsAt,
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
            if (_r.sample) ...[
              const SizedBox(height: 14),
              SoftCard(
                outline: AppColors.border,
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Sample result (preview has no server). Saving adds this sample course.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ),
            ],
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
                        child: Text(
                          _code.split(' ').first.characters.take(4).toString(),
                          style: const TextStyle(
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
                              [
                                if (_r.section.isNotEmpty)
                                  'Section ${_r.section}',
                                if (_r.instructor.isNotEmpty) _r.instructor,
                              ].join(' · '),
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
                  if (_r.meetings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Class',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _classLine,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_r.weights.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _WeightsLine(weights: _r.weights),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _items.isEmpty
                        ? 'No dated items found'
                        : '${_items.length} deadline${_items.length == 1 ? '' : 's'}',
                    style: heading(19),
                  ),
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
                                    ? 'No date given · add it when you know'
                                    : f.deadline.needsCheck
                                    ? '${dayLabel(f.deadline.due!)} · check this'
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
        child: BigButton(
          label: 'Save course + $kept deadline${kept == 1 ? '' : 's'}',
          onTap: _save,
        ),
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

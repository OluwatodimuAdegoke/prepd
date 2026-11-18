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

/// One course: a card in its colour with progress, then Deadlines, Notes,
/// Slides and Info. Snap slides and add a deadline from the bottom.
class CourseScreen extends ConsumerStatefulWidget {
  const CourseScreen({super.key, required this.topicId});

  final String topicId;

  @override
  ConsumerState<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends ConsumerState<CourseScreen> {
  int _tab = 0;

  Future<void> _menu(Topic topic) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit course'),
              subtitle: const Text('Name, colour, class times, weights'),
              onTap: () => Navigator.pop(sheet, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Snap slides'),
              subtitle: const Text('Make a note from them later'),
              onTap: () => Navigator.pop(sheet, 'snap'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Slides and select mode'),
              onTap: () => Navigator.pop(sheet, 'slides'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.danger),
              title: Text(
                'Delete course',
                style: TextStyle(color: AppColors.danger),
              ),
              subtitle: const Text('Removes its slides, notes and deadlines'),
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'edit') context.push('/course/${topic.id}/edit');
    if (choice == 'slides') context.push('/topic/${topic.id}');
    if (choice == 'snap') context.push('/snap/${topic.id}');
    if (choice == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Delete ${topic.code}?'),
          content: const Text(
            'Its slides, notes and deadlines go too. This can’t be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text('Delete', style: TextStyle(color: AppColors.danger)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      ref.read(plannerProvider.notifier).forgetCourse(topic.id);
      ref.read(libraryProvider.notifier).deleteTopic(topic.id);
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final topic = lib.topic(widget.topicId);
    if (topic == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This course was deleted.')),
      );
    }
    final info = plan.course(topic.id);
    final all = plan.deadlinesFor(topic.id);
    final open = [
      for (final d in all)
        if (!d.done) d,
    ];
    final done = [
      for (final d in all)
        if (d.done) d,
    ];
    final finalExam = all.lastWhere(
      (d) => d.type == ItemType.exam && d.due != null,
      orElse: () =>
          const Deadline(id: '', topicId: '', type: ItemType.exam, title: ''),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: Row(
                children: [
                  SquareIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: 'Back',
                    onTap: () => context.pop(),
                  ),
                  Expanded(
                    child: Text(
                      topic.code,
                      textAlign: TextAlign.center,
                      style: heading(19),
                    ),
                  ),
                  SquareIconButton(
                    icon: Icons.more_horiz_rounded,
                    label: 'Course options',
                    onTap: () => _menu(topic),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 110),
                children: [
                  _Header(
                    topic: topic,
                    info: info,
                    done: done.length,
                    total: all.length,
                    finalExam: finalExam.id.isEmpty ? null : finalExam,
                  ),
                  const SizedBox(height: 18),
                  UnderlineTabs(
                    labels: const ['Deadlines', 'Notes', 'Slides', 'Info'],
                    selected: _tab,
                    onSelect: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: 16),
                  ...switch (_tab) {
                    0 => _deadlines(open, done, now),
                    1 => _notes(lib.notesFor(topic.id)),
                    2 => _slides(lib, topic),
                    _ => _info(info, plan.term),
                  },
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
              label: 'Deadline',
              icon: Icons.add_rounded,
              primary: false,
              expand: false,
              onTap: () => context.push('/deadline/new?course=${topic.id}'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BigButton(
                label: 'New note',
                icon: Icons.edit_note_rounded,
                onTap: () => startNewNote(context, ref, topicId: topic.id),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _deadlines(
    List<Deadline> open,
    List<Deadline> done,
    DateTime now,
  ) {
    if (open.isEmpty && done.isEmpty) {
      return [
        _Empty(
          text:
              'No deadlines yet. Add them one by one, or let the syllabus fill them in.',
          action: 'Add a deadline',
          onTap: () => context.push('/deadline/new?course=${widget.topicId}'),
        ),
      ];
    }
    return [
      for (final d in open)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DeadlineCard(deadline: d, now: now, showCourse: false),
        ),
      if (done.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Done', style: heading(17, color: AppColors.muted)),
        const SizedBox(height: 10),
        for (final d in done)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DeadlineCard(deadline: d, now: now, showCourse: false),
          ),
      ],
    ];
  }

  List<Widget> _notes(List<Note> notes) {
    if (notes.isEmpty) {
      return [
        _Empty(
          text:
              'No notes yet. Write one, or snap slides and turn them into a note.',
          action: 'New note',
          onTap: () => startNewNote(context, ref, topicId: widget.topicId),
        ),
      ];
    }
    return [
      for (final n in notes)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SoftCard(
            onTap: () => context.push('/note/${n.id}'),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const TypeTile(type: ItemType.reading, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title, style: heading(15)),
                      Text(
                        [
                          dayLabel(n.createdAt),
                          '${n.slideCount} slides',
                          if (n.contents.isNotEmpty) n.contents,
                        ].join(' · '),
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
        ),
    ];
  }

  List<Widget> _slides(LibraryState lib, Topic topic) {
    final all = lib.slidesFor(topic.id);
    final waiting = lib.waitingFor(topic.id).length;
    return [
      SoftCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              waiting == 0
                  ? 'All ${all.length} slides are in notes'
                  : '$waiting slide${waiting == 1 ? '' : 's'} waiting for a note',
              style: heading(16),
            ),
            const SizedBox(height: 4),
            Text(
              '${all.length} slides in this course',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: BigButton(
                    label: 'See slides',
                    primary: false,
                    onTap: () => context.push('/topic/${topic.id}'),
                  ),
                ),
                if (waiting > 0) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: BigButton(
                      label: 'Make note',
                      onTap: () => context.push('/generating/${topic.id}'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _info(CourseInfo? info, Term? term) {
    final rows = <(String, String)>[
      if (term != null) ('Term', term.name),
      if (info != null && info.section.isNotEmpty) ('Section', info.section),
      if (info != null && info.instructor.isNotEmpty)
        ('Instructor', info.instructor),
      if (info != null)
        for (final m in info.meetings)
          (
            weekdayShort[m.weekday - 1],
            '${_t(m.start)} to ${_t(m.end)}${m.room.isEmpty ? '' : ' · ${m.room}'}',
          ),
    ];
    return [
      SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          children: [
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No class times yet.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            for (var i = 0; i < rows.length; i++)
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                  border: i == rows.length - 1
                      ? null
                      : Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  children: [
                    Text(
                      rows[i].$1,
                      style: TextStyle(color: AppColors.muted, fontSize: 13.5),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        rows[i].$2,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (info != null && info.weights.isNotEmpty) ...[
        const SizedBox(height: 14),
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: WeightsBar(weights: info.weights),
        ),
      ],
      const SizedBox(height: 14),
      BigButton(
        label: 'Edit course',
        icon: Icons.edit_outlined,
        primary: false,
        onTap: () => context.push('/course/${widget.topicId}/edit'),
      ),
    ];
  }

  static String _t(int minutes) =>
      '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
}

class _Header extends StatelessWidget {
  const _Header({
    required this.topic,
    required this.info,
    required this.done,
    required this.total,
    required this.finalExam,
  });

  final Topic topic;
  final CourseInfo? info;
  final int done;
  final int total;
  final Deadline? finalExam;

  @override
  Widget build(BuildContext context) {
    final times = info?.meetings ?? const <Meeting>[];
    final days = times
        .map((m) => weekdayShort[m.weekday - 1])
        .toSet()
        .join(', ');
    final first = times.isEmpty ? null : times.first;
    final line = [
      if (first != null)
        '$days ${first.start ~/ 60}:${(first.start % 60).toString().padLeft(2, '0')}',
      if (first != null && first.room.isNotEmpty) first.room,
      if (info != null && info!.instructor.isNotEmpty) info!.instructor,
    ].join(' · ');
    const ink = Color(0xFF14110A);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: topic.color,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(topic.name, style: heading(26, color: ink)),
          if (line.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              line,
              style: const TextStyle(
                color: ink,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
          if (total > 0) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '$done of $total done',
                  style: const TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 12),
                if (finalExam != null)
                  Expanded(
                    child: Text(
                      '${finalExam!.title} ${monthShort[finalExam!.due!.month - 1]} ${finalExam!.due!.day}',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                minHeight: 8,
                color: ink,
                backgroundColor: ink.withValues(alpha: 0.18),
                semanticsLabel: 'Deadlines done',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Grade weights as one stacked bar with a legend.
class WeightsBar extends StatelessWidget {
  const WeightsBar({super.key, required this.weights});

  final List<GradeWeight> weights;

  static const _colors = [
    Color(0xFFF2C26B),
    Color(0xFFD59BF0),
    Color(0xFFFF8FB3),
    Color(0xFF9FB4FF),
    Color(0xFF8BE39B),
    Color(0xFF6FD3F0),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Grade weights', style: heading(15)),
        const SizedBox(height: 10),
        Semantics(
          label: weights
              .map((w) => '${w.label} ${percentLabel(w.percent)} percent')
              .join(', '),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (var i = 0; i < weights.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: (weights[i].percent * 10).round().clamp(1, 1000),
                      child: ColoredBox(color: _colors[i % _colors.length]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (var i = 0; i < weights.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _colors[i % _colors.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${weights[i].label} ${percentLabel(weights[i].percent)}%',
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.action, required this.onTap});

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(color: AppColors.muted, height: 1.4)),
          const SizedBox(height: 12),
          TextButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

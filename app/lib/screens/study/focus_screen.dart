import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/focus_timer.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/main_shell.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/duration_dialog.dart';
import '../../widgets/prepd_ui.dart';
import 'study_screen.dart';

/// The Study tab: a focus timer for a course or deadline, this week's
/// study time, and the flashcards.
class StudyTab extends ConsumerStatefulWidget {
  const StudyTab({super.key, this.deadlineId});

  /// Set when you arrive from a deadline's "Start a focus session".
  final String? deadlineId;

  @override
  ConsumerState<StudyTab> createState() => _StudyTabState();
}

class _StudyTabState extends ConsumerState<StudyTab> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _applyDeadline();
  }

  @override
  void didUpdateWidget(StudyTab old) {
    super.didUpdateWidget(old);
    if (old.deadlineId != widget.deadlineId) _applyDeadline();
  }

  void _applyDeadline() {
    final id = widget.deadlineId;
    if (id == null) return;
    final d = ref.read(plannerProvider).deadline(id);
    if (d == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(focusTimerProvider.notifier)
          .choose(topicId: d.topicId, deadlineId: d.id, label: d.title);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_tab == 0 &&
        MediaQuery.orientationOf(context) == Orientation.landscape) {
      return const Scaffold(body: SafeArea(child: _LandscapeFocus()));
    }
    final due = ref.watch(libraryProvider.select((l) => l.dueCards.length));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Study', style: heading(30)),
                    ),
                  ),
                  if (due > 0)
                    SoftCard(
                      radius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      onTap: () => context.push('/flashcards'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('$due cards due', style: heading(14)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
              child: TextTabs(
                labels: const ['Focus', 'Flashcards'],
                selected: _tab,
                onSelect: (i) => setState(() => _tab = i),
              ),
            ),
            Expanded(
              child: _tab == 0
                  ? const _FocusView()
                  : const FlashcardsOverview(),
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusView extends ConsumerWidget {
  const _FocusView();

  static const _lengths = [25, 50, 90];

  Future<void> _pickCourse(BuildContext context, WidgetRef ref) async {
    final lib = ref.read(libraryProvider);
    final now = DateTime.now();
    final plan = ref.read(plannerProvider);
    final courses = courseTopics(lib);
    final soon = [
      for (final d in plan.dueWithin(now, 14))
        if (lib.topic(d.topicId) != null) d,
    ];
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text('For a deadline', style: heading(16)),
              const SizedBox(height: 6),
              for (final d in soon)
                ListTile(
                  leading: TypeTileSmall(type: d.type),
                  title: Text(d.title),
                  subtitle: Text(lib.topic(d.topicId)?.code ?? ''),
                  onTap: () {
                    ref
                        .read(focusTimerProvider.notifier)
                        .choose(
                          topicId: d.topicId,
                          deadlineId: d.id,
                          label: d.title,
                        );
                    Navigator.pop(sheet);
                  },
                ),
              const SizedBox(height: 10),
              Text('For a course', style: heading(16)),
              for (final t in courses)
                ListTile(
                  leading: CourseTile(topic: t, size: 36),
                  title: Text(t.code),
                  subtitle: Text(t.name),
                  onTap: () {
                    ref
                        .read(focusTimerProvider.notifier)
                        .choose(topicId: t.id, label: 'Study ${t.code}');
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(focusTimerProvider);
    final control = ref.read(focusTimerProvider.notifier);
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final topic = timer.topicId == null ? null : lib.topic(timer.topicId!);
    final now = DateTime.now();
    final week = plan.focusWeek(now);
    final weekTotal = week.fold(0, (a, b) => a + b);
    final byCourse = plan.focusByCourse(now).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final flipOn = ref.watch(settingsProvider.select((s) => s.flipToFocus));
    final pickups = plan.pickupsThisWeek(now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, navClearance),
      children: [
        if (timer.finished != null) ...[
          _FinishCard(done: timer.finished!),
          const SizedBox(height: 16),
        ],
        Center(
          child: SoftCard(
            radius: 16,
            onTap: timer.started ? null : () => _pickCourse(context, ref),
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            semanticLabel: 'Studying for ${timer.label}. Change',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (topic != null)
                  CourseTile(topic: topic, size: 36)
                else
                  const TypeTileSmall(type: ItemType.focus),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    timer.isBreak
                        ? 'Break · ${timer.total.inMinutes} min'
                        : timer.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: heading(14.5),
                  ),
                ),
                if (!timer.started) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.expand_more_rounded, color: AppColors.ink),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        _BigDigits(timer: timer),
        const SizedBox(height: 16),
        if (!timer.started)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              for (final m in _lengths)
                ToggleChip(
                  label: '$m min',
                  selected: timer.total.inMinutes == m,
                  onTap: () => control.setLength(Duration(minutes: m)),
                ),
              ToggleChip(
                label: _lengths.contains(timer.total.inMinutes)
                    ? 'Custom'
                    : '${timer.total.inMinutes} min',
                selected: !_lengths.contains(timer.total.inMinutes),
                onTap: () async {
                  final d = await askDuration(
                    context,
                    title: 'Focus for how long?',
                    units: const [TimeUnit.minutes, TimeUnit.hours],
                    max: 600,
                  );
                  if (d != null && d.inMinutes <= 600) control.setLength(d);
                },
              ),
            ],
          ),
        const SizedBox(height: 16),
        if (!timer.started)
          BigButton(
            key: const ValueKey('focus-start'),
            label: 'Start focus',
            icon: Icons.play_arrow_rounded,
            onTap: control.start,
          )
        else
          Row(
            children: [
              BigButton(
                label: 'Stop',
                primary: false,
                expand: false,
                onTap: control.stop,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigButton(
                  label: timer.running ? 'Pause' : 'Resume',
                  icon: timer.running
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  onTap: timer.running ? control.pause : control.start,
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),
        SoftCard(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          child: Row(
            children: [
              TypeTile(
                type: ItemType.focus,
                size: 40,
                icon: timer.faceDown
                    ? Icons.phone_android_rounded
                    : Icons.screen_rotation_alt_rounded,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Flip to focus', style: heading(15)),
                    Text(
                      !flipOn
                          ? 'Off'
                          : timer.faceDown && timer.running
                          ? 'Face down. Picking it up pauses.'
                          : 'Put your phone face down to start.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey('flip-switch'),
                value: flipOn,
                onChanged: (v) => ref
                    .read(settingsProvider.notifier)
                    .update((s) => s.copyWith(flipToFocus: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SoftCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Semantics(
                label: 'Minutes studied each day this week',
                child: SizedBox(
                  height: 44,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 7; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Container(
                          width: 9,
                          height: week[i] == 0
                              ? 4
                              : math
                                    .max(
                                      6,
                                      44 *
                                          week[i] /
                                          math.max(1, week.reduce(math.max)),
                                    )
                                    .toDouble(),
                          decoration: BoxDecoration(
                            color: week[i] == 0
                                ? AppColors.fill
                                : (i == now.weekday - 1
                                      ? AppColors.accent
                                      : AppColors.series2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_hm(weekTotal)} this week'
                      '${pickups > 0 ? ' · $pickups pick-up${pickups == 1 ? '' : 's'}' : ''}',
                      style: heading(15),
                    ),
                    Text(
                      byCourse.isEmpty
                          ? 'Nothing logged yet'
                          : byCourse
                                .take(2)
                                .map(
                                  (e) =>
                                      '${lib.topic(e.key)?.code ?? 'Course'} ${_hm(e.value)}',
                                )
                                .join(' · '),
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _hm(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }
}

class TypeTileSmall extends StatelessWidget {
  const TypeTileSmall({super.key, required this.type});
  final ItemType type;

  @override
  Widget build(BuildContext context) => TypeTile(type: type, size: 36);
}

class _BigDigits extends StatelessWidget {
  const _BigDigits({required this.timer, this.height = 150});

  final FocusTimerState timer;

  /// How tall the digit row is; the tiles scale to fit it.
  final double height;

  @override
  Widget build(BuildContext context) {
    final left = timer.remaining;
    final h = left.inHours;
    final m = (left.inMinutes % 60).toString().padLeft(2, '0');
    final sec = (left.inSeconds % 60).toString().padLeft(2, '0');
    final text = h > 0 ? '$h:$m:$sec' : '$m:$sec';
    final done = (timer.total - left).inMinutes;
    final ends = DateTime.now().add(left);
    final status = timer.started && !timer.running
        ? 'paused'
        : 'ends ${hm(ends)}';
    final total = timer.total.inMinutes;
    final leftLabel = timer.started
        ? '$done min done${timer.pickups > 0 ? ' · ${timer.pickups} pick-up${timer.pickups == 1 ? '' : 's'}' : ''}'
        : (total >= 60 && total % 60 == 0 ? '${total ~/ 60} h' : '$total min');
    return Semantics(
      label:
          '${left.inMinutes} minutes ${left.inSeconds % 60} seconds left, $status',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: FittedBox(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final ch in text.split(''))
                    ch == ':'
                        // Two dots drawn to fit the gap (a ":" glyph this
                        // size is wider than the gap and slid under a tile).
                        ? SizedBox(
                            width: 26,
                            height: 150,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < 2; i++)
                                  Container(
                                    width: 10,
                                    height: 10,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.muted,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Container(
                            width: 64,
                            height: 150,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    ch,
                                    style: AppText.mono(
                                      92,
                                      color: AppColors.ink,
                                      height: 1,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                // The flip-clock seam.
                                Container(height: 2, color: AppColors.ground),
                              ],
                            ),
                          ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: timer.started ? timer.progress : 0,
              minHeight: 6,
              color: AppColors.accent,
              backgroundColor: AppColors.fill,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  leftLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Landscape: the digits fill the left, the controls sit on the right,
/// and nothing scrolls.
class _LandscapeFocus extends ConsumerWidget {
  const _LandscapeFocus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(focusTimerProvider);
    final control = ref.read(focusTimerProvider.notifier);
    final topic = timer.topicId == null
        ? null
        : ref.watch(libraryProvider.select((l) => l.topic(timer.topicId!)));
    return LayoutBuilder(
      builder: (context, box) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Row(
          children: [
            Expanded(
              child: Center(
                child: _BigDigits(
                  timer: timer,
                  height: math.max(80, box.maxHeight - 32 - 60),
                ),
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: 250,
              child: timer.finished != null
                  ? Center(
                      child: SingleChildScrollView(
                        child: _FinishCard(done: timer.finished!),
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SoftCard(
                          radius: 16,
                          onTap: timer.started
                              ? null
                              : () => const _FocusView()._pickCourse(
                                  context,
                                  ref,
                                ),
                          padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                          child: Row(
                            children: [
                              if (topic != null)
                                CourseTile(topic: topic, size: 34)
                              else
                                const TypeTileSmall(type: ItemType.focus),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  timer.isBreak
                                      ? 'Break · ${timer.total.inMinutes} min'
                                      : timer.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: heading(14),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (!timer.started)
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final m in _FocusView._lengths)
                                ToggleChip(
                                  label: '$m min',
                                  selected: timer.total.inMinutes == m,
                                  onTap: () =>
                                      control.setLength(Duration(minutes: m)),
                                ),
                            ],
                          ),
                        const SizedBox(height: 12),
                        if (!timer.started)
                          BigButton(
                            label: 'Start focus',
                            icon: Icons.play_arrow_rounded,
                            onTap: control.start,
                          )
                        else ...[
                          BigButton(
                            label: timer.running ? 'Pause' : 'Resume',
                            icon: timer.running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            onTap: timer.running
                                ? control.pause
                                : control.start,
                          ),
                          const SizedBox(height: 10),
                          BigButton(
                            label: 'Stop',
                            primary: false,
                            onTap: control.stop,
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when a session or break runs out: what you did, and what next.
class _FinishCard extends ConsumerWidget {
  const _FinishCard({required this.done});

  final FinishedFocus done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final control = ref.read(focusTimerProvider.notifier);
    final next = done.lastFocus.inMinutes;
    final detail = done.wasBreak
        ? 'Ready for the next round?'
        : [
            done.label,
            if (done.pickups > 0)
              '${done.pickups} pick-up${done.pickups == 1 ? '' : 's'}'
            else
              'no pick-ups',
          ].join(' · ');
    return SoftCard(
      key: const ValueKey('finish-card'),
      color: AppColors.accent,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            done.wasBreak ? 'Break’s over' : '${done.minutes} min done',
            style: heading(26, color: AppColors.onAccent),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: TextStyle(
              color: AppColors.onAccent,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          if (!done.wasBreak) ...[
            _CardButton(
              label: 'Take a 10 min break',
              filled: true,
              onTap: () => control.startBreak(const Duration(minutes: 10)),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: _CardButton(
                  label: done.wasBreak
                      ? 'Start $next min'
                      : 'Another $next min',
                  filled: done.wasBreak,
                  onTap: control.anotherRound,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CardButton(
                  label: 'Done',
                  filled: false,
                  onTap: control.dismissFinished,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.label,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled
          ? AppColors.onAccent
          : AppColors.onAccent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: filled ? AppColors.accent : AppColors.onAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

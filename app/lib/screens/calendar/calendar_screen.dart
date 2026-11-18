import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/main_shell.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/prepd_ui.dart';

enum CalendarMode { agenda, month, day }

/// Calendar with three views (like the iPhone calendar):
/// - Agenda: a compact month grid with coloured marks that folds down to
///   one week, over a scrolling list grouped Today, Tomorrow, then dates.
/// - Month: the whole month with coloured chips in each day.
/// - Day: the day on an hour grid, free time shown, plan focus into it.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _day = dateOnly(DateTime.now());
  CalendarMode _mode = CalendarMode.agenda;

  void _shift(int step) => setState(() {
    if (_mode == CalendarMode.day) {
      _day = _day.plusDays(step);
      return;
    }
    final m = DateTime(_day.year, _day.month + step, 1);
    final today = dateOnly(DateTime.now());
    _day = today.year == m.year && today.month == m.month ? today : m;
  });

  void _pick(DateTime d) => setState(() => _day = d);

  /// The header +: a deadline due on the day you're looking at, or a
  /// focus session planned on it.
  Future<void> _add() async {
    final day = _day;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const TypeTile(type: ItemType.exam, size: 40),
              title: const Text('Add a deadline'),
              subtitle: Text('Due ${dayLabel(day)}'),
              onTap: () => Navigator.pop(sheet, 'deadline'),
            ),
            ListTile(
              leading: const TypeTile(type: ItemType.focus, size: 40),
              title: const Text('Plan a focus session'),
              subtitle: Text('On ${dayLabel(day)}'),
              onTap: () => Navigator.pop(sheet, 'focus'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'deadline') {
      final d =
          '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      context.push('/deadline/new?date=$d');
      return;
    }
    final now = DateTime.now();
    final next = now.add(Duration(minutes: 15 - now.minute % 15));
    final time = await showTimePicker(
      context: context,
      initialTime: dateOnly(now) == day
          ? TimeOfDay(hour: next.hour, minute: next.minute)
          : const TimeOfDay(hour: 16, minute: 0),
    );
    if (time == null || !mounted) return;
    await planFocusSheet(
      context,
      ref,
      day.add(Duration(hours: time.hour, minutes: time.minute)),
      180,
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(plannerProvider);
    final term = plan.term;
    final isDay = _mode == CalendarMode.day;
    final sub = [
      if (term != null && term.contains(_day)) 'Week ${term.weekOf(_day)}',
      if (isDay) _monthLong[_day.month - 1] else ?term?.name,
    ].join(' · ');

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (sub.isNotEmpty)
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        Semantics(
                          header: true,
                          child: isDay
                              ? Text(
                                  '${_weekdayLong[_day.weekday - 1]} ${_day.day}',
                                  style: heading(26),
                                )
                              : Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${_monthLong[_day.month - 1]} ',
                                      ),
                                      TextSpan(
                                        text: '${_day.year}',
                                        style: TextStyle(
                                          color: AppColors.accentText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: heading(26),
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (dateOnly(DateTime.now()) != _day)
                    TextButton(
                      onPressed: () => _pick(dateOnly(DateTime.now())),
                      child: const Text('Today'),
                    ),
                  HeaderCapsule(
                    actions: [
                      CapsuleAction(
                        icon: Icons.chevron_left_rounded,
                        label: isDay ? 'Previous day' : 'Previous month',
                        onTap: () => _shift(-1),
                      ),
                      CapsuleAction(
                        icon: Icons.chevron_right_rounded,
                        label: isDay ? 'Next day' : 'Next month',
                        onTap: () => _shift(1),
                      ),
                    ],
                    addKey: const ValueKey('calendar-add'),
                    addLabel: 'Add to calendar',
                    onAdd: _add,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
              child: _ModeSwitch(
                mode: _mode,
                onChanged: (m) => setState(() => _mode = m),
              ),
            ),
            Expanded(
              child: switch (_mode) {
                CalendarMode.agenda => _AgendaView(day: _day, onPick: _pick),
                CalendarMode.month => _FullMonth(
                  day: _day,
                  onOpen: (d) => setState(() {
                    _day = d;
                    _mode = CalendarMode.agenda;
                  }),
                ),
                CalendarMode.day => ListView(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, navClearance),
                  children: [
                    _WeekStrip(day: _day, onPick: _pick),
                    const SizedBox(height: 18),
                    _DaySchedule(day: _day),
                  ],
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

const _weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final CalendarMode mode;
  final ValueChanged<CalendarMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          for (final (m, label) in const [
            (CalendarMode.agenda, 'Agenda'),
            (CalendarMode.month, 'Month'),
            (CalendarMode.day, 'Day'),
          ])
            Expanded(
              child: Semantics(
                selected: m == mode,
                button: true,
                child: Material(
                  color: m == mode ? AppColors.ink : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: ValueKey('cal-${label.toLowerCase()}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onChanged(m),
                    child: SizedBox(
                      height: 36,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: m == mode
                                ? AppColors.ground
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Everything on [day] the calendar shows, for courses that still exist.
List<PlanEntry> _entriesOn(WidgetRef ref, DateTime day) {
  final lib = ref.watch(libraryProvider);
  return ref
      .watch(plannerProvider)
      .planFor(day, codeLookup(lib))
      .where((e) => e.topicId == null || lib.topic(e.topicId!) != null)
      .toList();
}

Color _colorOf(PlanEntry e) => e.type.colors(light: AppColors.isLight).$2;

/// Opens what a calendar row is about.
void _openEntry(BuildContext context, PlanEntry e) {
  if (e.deadlineId != null) {
    context.push('/deadline/${e.deadlineId}');
  } else if (e.type == ItemType.focus) {
    context.go('/study');
  } else if (e.topicId != null) {
    context.push('/course/${e.topicId}');
  }
}

/// Monday-first weeks covering [day]'s month.
List<List<DateTime>> _weeksOf(DateTime day) {
  final first = DateTime(day.year, day.month, 1);
  final start = first.plusDays(-(first.weekday - 1));
  final days = DateTime(day.year, day.month + 1, 0).day;
  final rows = ((first.weekday - 1 + days) / 7).ceil();
  return [
    for (var r = 0; r < rows; r++)
      [for (var c = 0; c < 7; c++) start.plusDays(r * 7 + c)],
  ];
}

const _weekdayHeads = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

Widget _weekdayRow({double fontSize = 10.5}) => Row(
  children: [
    for (var i = 0; i < 7; i++)
      Expanded(
        child: Center(
          child: Text(
            _weekdayHeads[i],
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: i >= 5 ? AppColors.faint : AppColors.muted,
            ),
          ),
        ),
      ),
  ],
);

/// Mon–Sun of [day]'s week; the chosen day is coral. A dot marks days
/// with something due.
class _WeekStrip extends ConsumerWidget {
  const _WeekStrip({required this.day, required this.onPick});

  final DateTime day;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(plannerProvider);
    final monday = day.plusDays(-(day.weekday - 1));
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (context) {
              final d = monday.plusDays(i);
              final on = d == day;
              final due = plan.deadlines.any(
                (x) => !x.done && x.due != null && dateOnly(x.due!) == d,
              );
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Semantics(
                    selected: on,
                    button: true,
                    label: dayLabel(d),
                    excludeSemantics: true,
                    child: Material(
                      color: on ? AppColors.accent : AppColors.surface,
                      borderRadius: BorderRadius.circular(15),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(15),
                        onTap: () => onPick(d),
                        child: SizedBox(
                          height: 60,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                weekdayShort[i].substring(0, 1),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: on
                                      ? AppColors.onAccent
                                      : AppColors.muted,
                                ),
                              ),
                              Text(
                                '${d.day}',
                                style: heading(
                                  17,
                                  color: on ? AppColors.onAccent : null,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: due
                                      ? (on
                                            ? AppColors.onAccent
                                            : const Color(0xFFF2C26B))
                                      : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// One thing placed on the hour grid.
class _Placed {
  _Placed(this.entry, this.start, this.end);
  final PlanEntry entry;
  final int start; // minutes after midnight
  final int end;
  int lane = 0;
  int lanes = 1;
}

class _DaySchedule extends ConsumerWidget {
  const _DaySchedule({required this.day});

  final DateTime day;

  static const _hour = 56.0;
  static const _gutter = 44.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final now = DateTime.now();
    final term = plan.term;
    final entries = plan
        .planFor(day, codeLookup(lib))
        .where((e) => e.topicId == null || lib.topic(e.topicId!) != null)
        .toList();

    int mins(DateTime t) => t.hour * 60 + t.minute;
    // Deadlines are moments, not blocks; they show as flags.
    final blocks = <_Placed>[
      for (final e in entries)
        if (e.end != null || e.type == ItemType.classSession)
          _Placed(
            e,
            mins(e.time),
            mins(e.end ?? e.time.add(const Duration(minutes: 50))),
          ),
    ]..sort((a, b) => a.start.compareTo(b.start));
    final flags = [
      for (final e in entries)
        if (e.end == null && e.type != ItemType.classSession) e,
    ];

    // Lay overlapping blocks side by side.
    final active = <_Placed>[];
    var group = <_Placed>[];
    void closeGroup() {
      final n = group.fold(0, (m, p) => math.max(m, p.lane + 1));
      for (final p in group) {
        p.lanes = n;
      }
      group = [];
    }

    for (final b in blocks) {
      active.removeWhere((a) => a.end <= b.start);
      if (active.isEmpty) closeGroup();
      final used = {for (final a in active) a.lane};
      var lane = 0;
      while (used.contains(lane)) {
        lane++;
      }
      b.lane = lane;
      active.add(b);
      group.add(b);
    }
    closeGroup();

    var first = 8 * 60, last = 21 * 60;
    for (final b in blocks) {
      first = math.min(first, (b.start ~/ 60) * 60);
      last = math.max(last, ((b.end + 59) ~/ 60) * 60);
    }
    for (final f in flags) {
      final m = mins(f.time);
      first = math.min(first, (m ~/ 60) * 60);
      last = math.max(last, math.min(24 * 60, ((m + 60) ~/ 60) * 60));
    }
    double y(int m) => (m - first) / 60 * _hour;
    final height = y(last) + 12;

    // Free stretches of an hour or more, from now on.
    final isToday = dateOnly(now) == day;
    final earliest = isToday
        ? math.max(first, ((mins(now) + 14) ~/ 15) * 15)
        : first;
    final free = <(int, int)>[];
    if (dateOnly(now).isAfter(day) == false) {
      var cursor = earliest;
      for (final b in blocks) {
        if (b.start - cursor >= 60) free.add((cursor, b.start));
        cursor = math.max(cursor, b.end);
      }
      final dayEnd = math.min(last, 22 * 60);
      if (dayEnd - cursor >= 60) free.add((cursor, dayEnd));
    }

    final onBreak = term != null && term.isBreak(day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onBreak)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SoftCard(
              child: Text(
                'Break: no classes this day.',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          ),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth - _gutter;
              String t(int m) =>
                  '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var m = first; m <= last; m += 60) ...[
                    Positioned(
                      left: 0,
                      top: y(m) - 8,
                      child: Text(
                        t(m),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.faint,
                        ),
                      ),
                    ),
                    Positioned(
                      left: _gutter,
                      right: 0,
                      top: y(m),
                      child: Container(height: 1, color: AppColors.border),
                    ),
                  ],
                  for (final (a, b) in free)
                    Positioned(
                      left: _gutter + 6,
                      width: w - 6,
                      top: y(a) + 4,
                      height: y(b) - y(a) - 8,
                      child: _FreeSlot(
                        from: t(a),
                        to: t(b),
                        onPlan: () => planFocusSheet(
                          context,
                          ref,
                          day.add(Duration(minutes: a)),
                          b - a,
                        ),
                      ),
                    ),
                  for (final p in blocks)
                    Positioned(
                      left: _gutter + 6 + (w - 6) * p.lane / p.lanes,
                      width: (w - 6) / p.lanes - (p.lanes > 1 ? 4 : 0),
                      top: y(p.start) + 1,
                      height: math.max(26, y(p.end) - y(p.start) - 3),
                      child: _Block(
                        entry: p.entry,
                        past:
                            isToday && p.end <= mins(now) ||
                            dateOnly(now).isAfter(day),
                      ),
                    ),
                  for (final f in flags)
                    Positioned(
                      left: _gutter + 6,
                      right: 0,
                      top: math.min(y(mins(f.time)) - 15, height - 34),
                      child: _Flag(entry: f),
                    ),
                  if (isToday && mins(now) >= first && mins(now) <= last) ...[
                    Positioned(
                      left: _gutter - 2,
                      right: 0,
                      top: y(mins(now)),
                      child: Container(height: 2, color: AppColors.accent),
                    ),
                    Positioned(
                      left: _gutter - 6,
                      top: y(mins(now)) - 4,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.entry, required this.past});

  final PlanEntry entry;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final (_, c) = e.type.colors(light: AppColors.isLight);
    final focus = e.type == ItemType.focus;
    final when = '${hm(e.time)}${e.end == null ? '' : '–${hm(e.end!)}'}';
    final detail = [
      when,
      if (e.room.isNotEmpty) e.room,
      if (focus) e.subtitle.replaceFirst('Focus · ', ''),
    ].join(' · ');
    return Opacity(
      opacity: past ? 0.55 : 1,
      child: Material(
        color: focus ? Colors.transparent : c.withValues(alpha: 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: focus ? BorderSide(color: c, width: 1.5) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (e.deadlineId != null) {
              context.push('/deadline/${e.deadlineId}');
            } else if (focus) {
              context.go('/study');
            } else if (e.topicId != null) {
              context.push('/course/${e.topicId}');
            }
          },
          child: Container(
            decoration: focus
                ? null
                : BoxDecoration(
                    border: Border(left: BorderSide(color: c, width: 4)),
                  ),
            padding: const EdgeInsets.fromLTRB(10, 5, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: heading(13.5),
                ),
                Flexible(
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag({required this.entry});
  final PlanEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final (_, c) = e.type.colors(light: AppColors.isLight);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: e.deadlineId == null
            ? null
            : () => context.push('/deadline/${e.deadlineId}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Transform.rotate(
                angle: math.pi / 4,
                child: Container(width: 8, height: 8, color: c),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  '${hm(e.time)} · ${e.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: heading(12.5),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  e.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FreeSlot extends StatelessWidget {
  const _FreeSlot({required this.from, required this.to, required this.onPlan});

  final String from;
  final String to;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPlan,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Free $from – $to',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
              Text(
                '+ Plan focus',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.accentText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Agenda: a month grid with coloured marks that folds into the chosen
/// week (drag or tap the handle, or start scrolling), over one list of the
/// days ahead grouped Today, Tomorrow, then by date.
class _AgendaView extends ConsumerStatefulWidget {
  const _AgendaView({required this.day, required this.onPick});

  final DateTime day;
  final ValueChanged<DateTime> onPick;

  @override
  ConsumerState<_AgendaView> createState() => _AgendaViewState();
}

class _AgendaViewState extends ConsumerState<_AgendaView> {
  bool _open = true;

  void _toggle([bool? open]) => setState(() => _open = open ?? !_open);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = dateOnly(now);
    final term = ref.watch(plannerProvider.select((p) => p.term));
    final weeks = _weeksOf(widget.day);
    final shown = _open
        ? weeks
        : [
            for (final w in weeks)
              if (w.contains(widget.day)) w,
          ];

    // The list: the next four weeks from the chosen day, days with
    // something on them.
    final groups = <(DateTime, List<PlanEntry>)>[];
    for (var i = 0; i < 28; i++) {
      final d = widget.day.plusDays(i);
      final e = _entriesOn(ref, d);
      if (e.isNotEmpty) groups.add((d, e));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _weekdayRow(),
        ),
        const SizedBox(height: 4),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final w in shown)
                  Row(
                    children: [
                      for (final d in w)
                        Expanded(
                          child: _MiniDay(
                            day: d,
                            inMonth: d.month == widget.day.month,
                            today: d == today,
                            selected: d == widget.day,
                            onBreak: term?.isBreak(d) ?? false,
                            entries: _entriesOn(ref, d),
                            onTap: () => widget.onPick(d),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Semantics(
          button: true,
          label: _open ? 'Show one week' : 'Show the whole month',
          excludeSemantics: true,
          child: GestureDetector(
            key: const ValueKey('agenda-handle'),
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            onVerticalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -100) _toggle(false);
              if (v > 100) _toggle(true);
            },
            child: SizedBox(
              height: 22,
              child: Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
        ),
        Container(height: 1, color: AppColors.border),
        Expanded(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              if (_open && (n.scrollDelta ?? 0) > 4 && n.metrics.pixels > 24) {
                _toggle(false);
              }
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, navClearance),
              children: [
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(
                      'Nothing in the next four weeks. Add a deadline or plan focus with +.',
                      style: TextStyle(color: AppColors.muted, height: 1.4),
                    ),
                  ),
                for (final (d, entries) in groups) ...[
                  _DayHeading(day: d, today: today),
                  for (final e in entries)
                    _AgendaRow(entry: e, past: (e.end ?? e.time).isBefore(now)),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One day in the compact grid: the number (today filled coral, the
/// chosen day ringed) over up to three coloured marks.
class _MiniDay extends StatelessWidget {
  const _MiniDay({
    required this.day,
    required this.inMonth,
    required this.today,
    required this.selected,
    required this.onBreak,
    required this.entries,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool today;
  final bool selected;
  final bool onBreak;
  final List<PlanEntry> entries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Classes happen every week; marks are for what stands out.
    final marks = [
      for (final e in entries)
        if (e.type != ItemType.classSession) _colorOf(e),
    ];
    final exam = entries.any((e) => e.type == ItemType.exam);
    return Semantics(
      button: true,
      selected: selected,
      label: [
        dayLabel(day),
        if (marks.isNotEmpty) '${marks.length} items',
        if (exam) 'exam',
        if (onBreak) 'break',
      ].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: today
                      ? AppColors.accent
                      : selected
                      ? AppColors.fill
                      : onBreak && inMonth
                      ? AppColors.surface
                      : Colors.transparent,
                  shape: BoxShape.circle,
                  border: exam && !today
                      ? Border.all(
                          color: ItemType.exam
                              .colors(light: AppColors.isLight)
                              .$2,
                          width: 1.5,
                        )
                      : null,
                ),
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: today || selected
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: today
                        ? AppColors.onAccent
                        : inMonth
                        ? (day.weekday >= 6 ? AppColors.muted : AppColors.ink)
                        : AppColors.faint.withValues(alpha: 0.5),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in (inMonth ? marks : const <Color>[]).take(3))
                    Container(
                      width: 8,
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final diff = daysBetween(today, day);
    final lead = switch (diff) {
      0 => 'TODAY',
      1 => 'TOMORROW',
      -1 => 'YESTERDAY',
      _ => weekdayShort[day.weekday - 1].toUpperCase(),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$lead  ',
              style: TextStyle(
                color: diff == 0 ? AppColors.accentText : AppColors.ink,
              ),
            ),
            TextSpan(
              text: '${monthShort[day.month - 1]} ${day.day}',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// A list row: coloured dot, the time (or range), title and where.
class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.entry, required this.past});

  final PlanEntry entry;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final isDue = e.deadlineId != null && e.type != ItemType.exam;
    final when = isDue
        ? 'Due ${hm(e.time)}'
        : e.end == null
        ? hm(e.time)
        : '${hm(e.time)} – ${hm(e.end!)}';
    final where = [if (e.room.isNotEmpty) e.room, e.subtitle].join(' · ');
    return Opacity(
      opacity: past ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openEntry(context, e),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _colorOf(e),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      when,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(e.title, style: heading(15)),
                    Text(
                      where,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Month: every day of the month with coloured chips for what's due,
/// exams and planned focus (classes left out: they'd fill every cell).
/// Tap a day to see it in Agenda.
class _FullMonth extends ConsumerWidget {
  const _FullMonth({required this.day, required this.onOpen});

  final DateTime day;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly(DateTime.now());
    final term = ref.watch(plannerProvider.select((p) => p.term));
    final weeks = _weeksOf(day);
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, navClearance),
      children: [
        _weekdayRow(fontSize: 10),
        const SizedBox(height: 6),
        for (final w in weeks)
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final d in w)
                  Expanded(
                    child: _MonthCell(
                      day: d,
                      inMonth: d.month == day.month,
                      today: d == today,
                      onBreak: term?.isBreak(d) ?? false,
                      entries: [
                        for (final e in _entriesOn(ref, d))
                          if (e.type != ItemType.classSession) e,
                      ],
                      onTap: () => onOpen(d),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.day,
    required this.inMonth,
    required this.today,
    required this.onBreak,
    required this.entries,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool today;
  final bool onBreak;
  final List<PlanEntry> entries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final more = entries.length - 3;
    return Semantics(
      button: true,
      label: [
        dayLabel(day),
        for (final e in entries) e.title,
        if (onBreak) 'break',
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 104,
          color: onBreak && inMonth ? AppColors.surface : null,
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 2),
          child: Column(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: today ? AppColors.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: today
                        ? AppColors.onAccent
                        : !inMonth
                        ? AppColors.faint.withValues(alpha: 0.5)
                        : day.weekday >= 6
                        ? AppColors.muted
                        : AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              if (inMonth)
                for (final e in entries.take(3))
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: _colorOf(e).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: _colorOf(e),
                      ),
                    ),
                  ),
              if (inMonth && more > 0)
                Text(
                  '+$more',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks how long and for which course, then puts a planned focus session
/// on the calendar at [start].
Future<void> planFocusSheet(
  BuildContext context,
  WidgetRef ref,
  DateTime start,
  int maxMinutes,
) async {
  final lib = ref.read(libraryProvider);
  final courses = courseTopics(lib);
  var minutes = math.min(50, maxMinutes);
  String? topicId;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Plan a focus session', style: heading(20)),
              Text(
                'Starts ${hm(start)}',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in [25, 50, 90])
                    if (m <= maxMinutes)
                      ToggleChip(
                        label: '$m min',
                        selected: minutes == m,
                        onTap: () => setState(() => minutes = m),
                      ),
                ],
              ),
              const SizedBox(height: 14),
              Text('For', style: heading(15)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ToggleChip(
                    label: 'Anything',
                    selected: topicId == null,
                    onTap: () => setState(() => topicId = null),
                  ),
                  for (final t in courses)
                    ToggleChip(
                      label: t.code,
                      selected: topicId == t.id,
                      onTap: () => setState(() => topicId = t.id),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              BigButton(
                label: 'Add to calendar',
                onTap: () => Navigator.pop(sheet, true),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true) return;
  final code = topicId == null ? null : lib.topic(topicId!)?.code;
  ref
      .read(plannerProvider.notifier)
      .planFocus(
        start: start,
        minutes: minutes,
        topicId: topicId,
        label: code == null ? 'Study' : 'Study $code',
      );
}

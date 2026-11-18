import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/prepd_ui.dart';

/// Add a deadline, or edit one ([deadlineId] set). [courseId] preselects
/// the course when adding from a course page.
class EditDeadlineScreen extends ConsumerStatefulWidget {
  const EditDeadlineScreen({
    super.key,
    this.deadlineId,
    this.courseId,
    this.date,
  });

  final String? deadlineId;
  final String? courseId;

  /// Preset due date when adding from a day in the Calendar.
  final DateTime? date;

  @override
  ConsumerState<EditDeadlineScreen> createState() => _EditDeadlineState();
}

class _EditDeadlineState extends ConsumerState<EditDeadlineScreen> {
  final _title = TextEditingController();
  final _weight = TextEditingController();
  final _room = TextEditingController();
  final _notes = TextEditingController();
  ItemType _type = ItemType.assignment;
  String? _course;
  DateTime? _date;
  TimeOfDay _time = const TimeOfDay(hour: 23, minute: 59);
  bool _tba = false;

  /// Show every course to choose from; off when the course is already
  /// known (adding from a course page, or editing).
  bool _choosing = true;
  Deadline? _existing;

  @override
  void initState() {
    super.initState();
    final id = widget.deadlineId;
    final d = id == null ? null : ref.read(plannerProvider).deadline(id);
    _existing = d;
    if (d != null) {
      _title.text = d.title;
      _weight.text = d.weight == null ? '' : percentLabel(d.weight!);
      _room.text = d.room;
      _notes.text = d.notes;
      _type = d.type;
      _course = d.topicId;
      _choosing = false;
      _tba = d.tba;
      if (d.due != null) {
        _date = dateOnly(d.due!);
        _time = TimeOfDay(hour: d.due!.hour, minute: d.due!.minute);
      }
    } else {
      _course = widget.courseId;
      _choosing = widget.courseId == null;
      _date = widget.date ?? dateOnly(DateTime.now()).plusDays(7);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _weight.dispose();
    _room.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      _course != null &&
      (_tba || _date != null);

  void _save() {
    if (!_valid) return;
    final due = _tba
        ? null
        : _date!.add(Duration(hours: _time.hour, minutes: _time.minute));
    final weight = double.tryParse(_weight.text.trim().replaceAll('%', ''));
    final planner = ref.read(plannerProvider.notifier);
    final old = _existing;
    if (old == null) {
      planner.addDeadline(
        topicId: _course!,
        type: _type,
        title: _title.text.trim(),
        due: due,
        weight: weight,
        room: _room.text.trim(),
        notes: _notes.text.trim(),
      );
    } else {
      planner.updateDeadline(
        old.copyWith(
          title: _title.text.trim(),
          type: _type,
          topicId: _course,
          due: due,
          clearDue: _tba,
          weight: weight,
          room: _room.text.trim(),
          notes: _notes.text.trim(),
          needsCheck: false,
        ),
      );
    }
    context.pop();
  }

  Future<void> _delete() async {
    final old = _existing;
    if (old == null) return;
    ref.read(plannerProvider.notifier).deleteDeadline(old.id);
    context.pop();
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final courses = courseTopics(ref.watch(libraryProvider));
    InputDecoration field(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 120),
          children: [
            Row(
              children: [
                SquareIconButton(
                  icon: Icons.close_rounded,
                  label: 'Cancel',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _existing == null ? 'New deadline' : 'Edit deadline',
                    style: heading(22),
                  ),
                ),
                if (_existing != null)
                  SquareIconButton(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete deadline',
                    onTap: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 22),
            TextField(
              key: const ValueKey('deadline-title'),
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: field('Title', hint: 'Lab 6: graphs'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 18),
            Text('Course', style: heading(16)),
            const SizedBox(height: 10),
            if (courses.isEmpty)
              Text(
                'Add a course first.',
                style: TextStyle(color: AppColors.muted),
              )
            else if (!_choosing && _course != null)
              Builder(
                builder: (context) {
                  final t = courses.where((c) => c.id == _course).firstOrNull;
                  return Row(
                    children: [
                      if (t != null) ...[
                        CourseTile(topic: t, size: 40),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          t == null ? 'Course' : '${t.code} · ${t.name}',
                          style: heading(15),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _choosing = true),
                        child: const Text('Change'),
                      ),
                    ],
                  );
                },
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in courses)
                    ToggleChip(
                      label: t.code,
                      selected: _course == t.id,
                      onTap: () => setState(() => _course = t.id),
                    ),
                ],
              ),
            const SizedBox(height: 18),
            Text('Type', style: heading(16)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ItemType.deadlineTypes)
                  ToggleChip(
                    label: t.label,
                    selected: _type == t,
                    onTap: () => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Text('Due', style: heading(16))),
                Text('Date TBA', style: TextStyle(color: AppColors.muted)),
                Switch(value: _tba, onChanged: (v) => setState(() => _tba = v)),
              ],
            ),
            if (!_tba)
              Row(
                children: [
                  Expanded(
                    child: SoftCard(
                      onTap: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _date ?? now,
                          firstDate: DateTime(now.year - 1),
                          lastDate: DateTime(now.year + 2),
                        );
                        if (picked != null) setState(() => _date = picked);
                      },
                      child: Text(
                        _date == null ? 'Pick a date' : dayLabel(_date!),
                        style: heading(15),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SoftCard(
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (picked != null) setState(() => _time = picked);
                    },
                    child: Text(
                      '${_time.hour}:${_time.minute.toString().padLeft(2, '0')}',
                      style: heading(15),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _weight,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: field('Weight %', hint: '10'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _room,
                    decoration: field('Room', hint: 'SCI 204'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 5,
              decoration: field('Notes'),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        child: BigButton(
          label: _existing == null ? 'Add deadline' : 'Save',
          onTap: _valid ? _save : null,
        ),
      ),
    );
  }
}

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../models/planner.dart';
import '../../providers/library_provider.dart';
import '../../providers/planner_provider.dart';
import '../../services/syllabus_reader.dart';
import '../../theme/app_colors.dart';
import '../../widgets/prepd_ui.dart';

/// Add a course by typing it in, or edit one ([topicId] set): code, name,
/// colour, section, teacher, weekly class times and (optional) grade
/// weights. When adding, the syllabus is an optional shortcut that fills
/// this in for you.
class CourseFormScreen extends ConsumerStatefulWidget {
  const CourseFormScreen({super.key, this.topicId});

  final String? topicId;

  @override
  ConsumerState<CourseFormScreen> createState() => _CourseFormState();
}

/// One class time that repeats on some weekdays (e.g. Mon, Wed 10:00–11:15
/// in SCI 204). Saved as one Meeting per day.
class _Slot {
  _Slot({
    Set<int>? days,
    this.start = const TimeOfDay(hour: 9, minute: 0),
    this.end = const TimeOfDay(hour: 9, minute: 50),
    String room = '',
  }) : days = days ?? {},
       room = TextEditingController(text: room);

  final Set<int> days;
  TimeOfDay start;
  TimeOfDay end;
  final TextEditingController room;

  int get startMin => start.hour * 60 + start.minute;
  int get endMin => end.hour * 60 + end.minute;
  bool get valid => days.isNotEmpty && endMin > startMin;
}

class _Weight {
  _Weight([String label = '', String percent = ''])
    : label = TextEditingController(text: label),
      percent = TextEditingController(text: percent);
  final TextEditingController label;
  final TextEditingController percent;
}

class _CourseFormState extends ConsumerState<CourseFormScreen> {
  /// Picks the syllabus (a PDF, or photos of each page), has the server
  /// read it, and opens the review screen. Preview has no server or
  /// picker, so it goes straight to a sample.
  Future<void> _readSyllabus({required bool pdf}) async {
    final files = Firebase.apps.isEmpty
        ? const <SyllabusFile>[]
        : pdf
        ? await _pickPdf()
        : await _snapPages();
    if (files == null || !mounted) return;
    final reader = ref.read(syllabusReaderProvider);
    final term = ref.read(plannerProvider).term;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final rootNav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => const _ReadingDialog(),
    );
    try {
      final result = await reader.read(files, term: term);
      rootNav.pop();
      router.push('/course/review', extra: result);
    } on SyllabusReadFailed catch (e) {
      rootNav.pop();
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      rootNav.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Couldn’t read that syllabus. Try again, or type it in.',
          ),
        ),
      );
    }
  }

  Future<List<SyllabusFile>?> _pickPdf() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (picked.isEmpty) return null;
    final bytes = await picked.first.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'That PDF is over 10 MB. Try photos of the dated pages.',
            ),
          ),
        );
      }
      return null;
    }
    return [SyllabusFile(bytes, 'application/pdf')];
  }

  /// Photos, one page at a time, until "Read it".
  Future<List<SyllabusFile>?> _snapPages() async {
    final picker = ImagePicker();
    final pages = <SyllabusFile>[];
    while (pages.length < 12) {
      final shot = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 2000,
        imageQuality: 80,
      );
      if (shot == null) break;
      pages.add(SyllabusFile(await shot.readAsBytes(), 'image/jpeg'));
      if (!mounted) return null;
      final more = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (context) => AlertDialog(
          title: Text('Page ${pages.length} added'),
          content: const Text('Snap the pages with dates and grade weights.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add a page'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Read it'),
            ),
          ],
        ),
      );
      if (more != true) break;
    }
    return pages.isEmpty ? null : pages;
  }

  final _code = TextEditingController();
  final _name = TextEditingController();
  final _section = TextEditingController();
  final _instructor = TextEditingController();
  final _slots = <_Slot>[];
  final _weights = <_Weight>[];
  int _color = 0;
  Topic? _topic;
  CourseInfo? _info;

  bool get _editing => widget.topicId != null;

  @override
  void initState() {
    super.initState();
    final lib = ref.read(libraryProvider);
    _color = lib.topics.length % AppColors.topicColors.length;
    final id = widget.topicId;
    if (id == null) {
      _slots.add(_Slot());
      return;
    }
    final topic = lib.topic(id);
    final info = ref.read(plannerProvider).course(id);
    _topic = topic;
    _info = info;
    if (topic != null) {
      _code.text = topic.code;
      _name.text = topic.name;
      final i = AppColors.topicColors.indexWhere(
        (c) => c.toARGB32() == topic.color.toARGB32(),
      );
      if (i >= 0) _color = i;
    }
    if (info != null) {
      _section.text = info.section;
      _instructor.text = info.instructor;
      // Meetings with the same time and room become one slot.
      final groups = <String, _Slot>{};
      for (final m in info.meetings) {
        final key = '${m.start}-${m.end}-${m.room}';
        groups
            .putIfAbsent(
              key,
              () => _Slot(
                start: TimeOfDay(hour: m.start ~/ 60, minute: m.start % 60),
                end: TimeOfDay(hour: m.end ~/ 60, minute: m.end % 60),
                room: m.room,
              ),
            )
            .days
            .add(m.weekday);
      }
      _slots.addAll(groups.values);
      for (final w in info.weights) {
        _weights.add(_Weight(w.label, percentLabel(w.percent)));
      }
    }
    if (_slots.isEmpty) _slots.add(_Slot());
  }

  @override
  void dispose() {
    for (final c in [_code, _name, _section, _instructor]) {
      c.dispose();
    }
    for (final s in _slots) {
      s.room.dispose();
    }
    for (final w in _weights) {
      w.label.dispose();
      w.percent.dispose();
    }
    super.dispose();
  }

  bool get _valid =>
      _code.text.trim().isNotEmpty &&
      _slots.every((s) => s.days.isEmpty || s.valid);

  List<Meeting> get _meetings => [
    for (final s in _slots)
      if (s.valid)
        for (final d in s.days.toList()..sort())
          Meeting(
            weekday: d,
            start: s.startMin,
            end: s.endMin,
            room: s.room.text.trim(),
          ),
  ];

  List<GradeWeight> get _gradeWeights => [
    for (final w in _weights)
      if (w.label.text.trim().isNotEmpty &&
          double.tryParse(w.percent.text.trim().replaceAll('%', '')) != null)
        GradeWeight(
          w.label.text.trim(),
          double.parse(w.percent.text.trim().replaceAll('%', '')),
        ),
  ];

  void _save() {
    if (!_valid) return;
    final code = _code.text.trim();
    final name = _name.text.trim().isEmpty ? code : _name.text.trim();
    final color = AppColors.topicColors[_color];
    final lib = ref.read(libraryProvider.notifier);
    final planner = ref.read(plannerProvider.notifier);
    final termId = _info?.termId.isNotEmpty == true
        ? _info!.termId
        : (ref.read(plannerProvider).term?.id ?? '');
    final old = _topic;
    final topic = old == null
        ? lib.addTopic(code, name, color)
        : Topic(
            id: old.id,
            code: code,
            name: name,
            color: color,
            kind: old.kind,
            starred: old.starred,
          );
    if (old != null) lib.updateTopic(topic);
    planner.setCourse(
      CourseInfo(
        topicId: topic.id,
        termId: termId,
        section: _section.text.trim(),
        instructor: _instructor.text.trim(),
        meetings: _meetings,
        weights: _gradeWeights,
      ),
    );
    if (_editing) {
      context.pop();
    } else {
      context.pushReplacement('/course/${topic.id}');
    }
  }

  Future<TimeOfDay?> _time(TimeOfDay initial) =>
      showTimePicker(context: context, initialTime: initial);

  InputDecoration _field(String label, {String? hint}) => InputDecoration(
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

  @override
  Widget build(BuildContext context) {
    final term = ref.watch(plannerProvider.select((p) => p.term));
    final weightTotal = _gradeWeights.fold(0.0, (a, w) => a + w.percent);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 120),
          children: [
            Row(
              children: [
                SquareIconButton(
                  icon: _editing
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  label: _editing ? 'Cancel' : 'Back',
                  onTap: () => context.pop(),
                ),
                const Spacer(),
                if (term != null)
                  Text(
                    term.name,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Semantics(
              header: true,
              child: Text(
                _editing ? 'Edit course' : 'Add a course',
                style: heading(32),
              ),
            ),
            if (!_editing) ...[
              const SizedBox(height: 16),
              _SyllabusShortcut(
                onPdf: () => _readSyllabus(pdf: true),
                onPhotos: () => _readSyllabus(pdf: false),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: Divider(color: AppColors.border)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'or type it in',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ),
                  Expanded(child: Divider(color: AppColors.border)),
                ],
              ),
            ],
            if (term == null) ...[
              const SizedBox(height: 16),
              SoftCard(
                outline: const Color(0xFFF2C26B),
                onTap: () => context.push('/term'),
                child: Text(
                  'No term dates yet. Classes show on your calendar once the term is set. Tap to set it.',
                  style: TextStyle(color: AppColors.ink, height: 1.4),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                SizedBox(
                  width: 130,
                  child: TextField(
                    key: const ValueKey('course-code'),
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: _field('Code', hint: 'CSC 211'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const ValueKey('course-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: _field('Name', hint: 'Data Structures'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: _section,
                    decoration: _field('Section', hint: '01'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _instructor,
                    textCapitalization: TextCapitalization.words,
                    decoration: _field('Teacher', hint: 'Dr. Osei'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Colour', style: heading(16)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < AppColors.topicColors.length; i++)
                  Semantics(
                    button: true,
                    selected: i == _color,
                    label: 'Colour ${i + 1}',
                    child: GestureDetector(
                      onTap: () => setState(() => _color = i),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.topicColors[i],
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: i == _color
                                ? AppColors.ink
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: i == _color
                            ? const Icon(
                                Icons.check_rounded,
                                color: AppColors.onTopic,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: Text('Class times', style: heading(19))),
                TextButton.icon(
                  onPressed: () => setState(() => _slots.add(_Slot())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add time'),
                ),
              ],
            ),
            Text(
              'Lecture, lab, tutorial: one line each. Leave the days empty if there’s no fixed time.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < _slots.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _SlotCard(
                  slot: _slots[i],
                  onChanged: () => setState(() {}),
                  onRemove: _slots.length == 1
                      ? null
                      : () => setState(() {
                          _slots.removeAt(i).room.dispose();
                        }),
                  pickTime: _time,
                  roomDecoration: _field('Room', hint: 'ENG 105'),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text('Grade weights (optional)', style: heading(19)),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _weights.add(_Weight())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add'),
                ),
              ],
            ),
            if (_weights.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (var i = 0; i < _weights.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _weights[i].label,
                          decoration: _field('Part', hint: 'Midterm'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: _weights[i].percent,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: _field('%', hint: '25'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => setState(() {
                          final w = _weights.removeAt(i);
                          w.label.dispose();
                          w.percent.dispose();
                        }),
                        icon: Icon(Icons.close_rounded, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              Text(
                'Adds up to ${percentLabel(weightTotal)}%',
                style: TextStyle(
                  color: weightTotal == 100
                      ? AppColors.muted
                      : const Color(0xFFF2C26B),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        child: BigButton(
          label: _editing ? 'Save' : 'Add course',
          onTap: _valid ? _save : null,
        ),
      ),
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.slot,
    required this.onChanged,
    required this.onRemove,
    required this.pickTime,
    required this.roomDecoration,
  });

  final _Slot slot;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final Future<TimeOfDay?> Function(TimeOfDay) pickTime;
  final InputDecoration roomDecoration;

  String _t(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final bad = slot.days.isNotEmpty && !slot.valid;
    return SoftCard(
      outline: bad ? AppColors.danger : null,
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      ToggleChip(
                        label: weekdayShort[d - 1],
                        selected: slot.days.contains(d),
                        onTap: () {
                          slot.days.contains(d)
                              ? slot.days.remove(d)
                              : slot.days.add(d);
                          onChanged();
                        },
                      ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remove this time',
                  onPressed: onRemove,
                  icon: Icon(Icons.close_rounded, color: AppColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                Expanded(
                  child: _TimeButton(
                    label: 'From',
                    value: _t(slot.start),
                    onTap: () async {
                      final t = await pickTime(slot.start);
                      if (t == null) return;
                      final length = slot.endMin - slot.startMin;
                      slot.start = t;
                      final end = slot.startMin + (length > 0 ? length : 50);
                      slot.end = TimeOfDay(
                        hour: (end ~/ 60).clamp(0, 23),
                        minute: end % 60,
                      );
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TimeButton(
                    label: 'To',
                    value: _t(slot.end),
                    onTap: () async {
                      final t = await pickTime(slot.end);
                      if (t == null) return;
                      slot.end = t;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TextField(
              controller: slot.room,
              decoration: roomDecoration.copyWith(fillColor: AppColors.fill),
            ),
          ),
          if (bad)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'The end time is before the start.',
                style: TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Text(label, style: TextStyle(color: AppColors.muted)),
              const Spacer(),
              Text(value, style: heading(16)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The optional shortcut: let the syllabus fill the form in.
class _SyllabusShortcut extends StatelessWidget {
  const _SyllabusShortcut({required this.onPdf, required this.onPhotos});

  final VoidCallback onPdf;
  final VoidCallback onPhotos;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TypeTile(type: ItemType.reading, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Have the syllabus?', style: heading(16)),
                    Text(
                      'Optional: we fill in the times, deadlines and weights for you to check.',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: BigButton(
                  label: 'Choose PDF',
                  icon: Icons.picture_as_pdf_outlined,
                  primary: false,
                  onTap: onPdf,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigButton(
                  label: 'Snap it',
                  icon: Icons.photo_camera_outlined,
                  primary: false,
                  onTap: onPhotos,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReadingDialog extends StatelessWidget {
  const _ReadingDialog();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Reading your syllabus', style: heading(16)),
                  const SizedBox(height: 2),
                  Text(
                    'Usually under a minute.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

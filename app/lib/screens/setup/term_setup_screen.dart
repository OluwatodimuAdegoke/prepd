import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/prepd_ui.dart';

/// A term's name and dates. Classes repeat weekly between them.
/// Edits [termId], or starts a new term when [createNew] (or when there
/// is no term yet); otherwise edits the current term.
class TermSetupScreen extends ConsumerStatefulWidget {
  const TermSetupScreen({
    super.key,
    this.thenAddCourse = false,
    this.termId,
    this.createNew = false,
  });

  /// First-time setup from Today: go on to adding a course after saving.
  final bool thenAddCourse;
  final String? termId;
  final bool createNew;

  @override
  ConsumerState<TermSetupScreen> createState() => _TermSetupState();
}

class _TermSetupState extends ConsumerState<TermSetupScreen> {
  final _name = TextEditingController();
  late DateTime _start;
  late DateTime _end;
  Term? _existing;

  @override
  void initState() {
    super.initState();
    final plan = ref.read(plannerProvider);
    final t = widget.createNew
        ? null
        : widget.termId == null
        ? plan.term
        : plan.terms.where((x) => x.id == widget.termId).firstOrNull;
    _existing = t;
    final now = DateTime.now();
    // A new term starts the Monday after the latest one ends.
    final latest = plan.terms.isEmpty
        ? null
        : plan.terms.map((x) => x.end).reduce((a, b) => a.isAfter(b) ? a : b);
    var from = dateOnly(now);
    if (widget.createNew && latest != null && latest.isAfter(from)) {
      from = dateOnly(latest).plusDays(1);
      while (from.weekday != DateTime.monday) {
        from = from.plusDays(1);
      }
    }
    final season = switch (from.month) {
      >= 8 => 'Fall',
      >= 5 => 'Summer',
      _ => 'Spring',
    };
    _name.text = t?.name ?? '$season ${from.year}';
    _start = t?.start ?? from;
    _end = t?.end ?? from.plusDays(7 * 15 + 4);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(_start.year - 2),
      lastDate: DateTime(_start.year + 3),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (!_end.isAfter(_start)) {
          _end = _start.plusDays(7 * 15);
        }
      } else if (picked.isAfter(_start)) {
        _end = picked;
      }
    });
  }

  void _save() {
    final name = _name.text.trim().isEmpty ? 'This term' : _name.text.trim();
    final planner = ref.read(plannerProvider.notifier);
    final old = _existing;
    if (old == null) {
      planner.newTerm(name: name, start: _start, end: _end);
      if (widget.thenAddCourse) {
        context.pushReplacement('/course/add');
      } else {
        context.pop();
      }
    } else {
      planner.setTerm(old.copyWith(name: name, start: _start, end: _end));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final breaks = _existing?.breaks ?? const <TermBreak>[];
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
                const Spacer(),
                if (_existing == null && widget.thenAddCourse)
                  Text(
                    'Step 1 of 2',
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
                _existing != null
                    ? 'Edit\n${_existing!.name}'
                    : widget.createNew
                    ? 'Start a\nnew term'
                    : 'Set up\nyour term',
                style: heading(32),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Classes repeat every week between these dates. You can change them later.',
              style: TextStyle(color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Term name',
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
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _DateCard('Starts', _start, () => _pick(true))),
                const SizedBox(width: 12),
                Expanded(child: _DateCard('Ends', _end, () => _pick(false))),
              ],
            ),
            const SizedBox(height: 14),
            SoftCard(
              child: Row(
                children: [
                  const TypeTile(type: ItemType.classSession),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Breaks', style: heading(15.5)),
                        Text(
                          breaks.isEmpty
                              ? 'None yet. Classes skip break days.'
                              : breaks
                                    .map(
                                      (b) =>
                                          '${b.label} · ${monthShort[b.start.month - 1]} ${b.start.day} to ${b.end.day}',
                                    )
                                    .join('\n'),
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
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        child: BigButton(
          label: widget.thenAddCourse ? 'Next: add your courses' : 'Save',
          onTap: _save,
        ),
      ),
    );
  }
}

class _DateCard extends StatelessWidget {
  const _DateCard(this.label, this.date, this.onTap);

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      semanticLabel: '$label ${dayLabel(date)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${monthShort[date.month - 1]} ${date.day}, ${date.year}',
            style: heading(15.5),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/planner.dart';
import '../../providers/planner_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/prepd_ui.dart';

/// All your terms: the one you're viewing, then upcoming and past ones.
/// Tap a term to switch to it; start the next one with New term.
class TermsScreen extends ConsumerWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(plannerProvider);
    final today = dateOnly(DateTime.now());
    final viewing = plan.term;
    final sorted = [...plan.terms]..sort((a, b) => b.start.compareTo(a.start));
    final upcoming = [
      for (final t in sorted)
        if (t.start.isAfter(today)) t,
    ];
    final now = [
      for (final t in sorted)
        if (t.contains(today)) t,
    ];
    final past = [
      for (final t in sorted)
        if (t.end.isBefore(today)) t,
    ];
    int courses(Term t) => plan.courses.where((c) => c.termId == t.id).length;

    Widget section(String title, List<Term> terms) {
      if (terms.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 10),
            child: Text(title, style: heading(17, color: AppColors.muted)),
          ),
          for (final t in terms)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TermCard(
                term: t,
                courses: courses(t),
                viewing: t.id == viewing?.id,
                week: t.contains(today) ? t.weekOf(today) : null,
                onTap: () {
                  ref.read(plannerProvider.notifier).selectTerm(t.id);
                  context.pop();
                },
                onEdit: () => context.push('/term?id=${t.id}'),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
          children: [
            Row(
              children: [
                SquareIconButton(
                  icon: Icons.arrow_back_rounded,
                  label: 'Back',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text('Terms', style: heading(26))),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tap a term to see its courses. Old terms keep their notes and deadlines.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            BigButton(
              key: const ValueKey('new-term'),
              label: 'New term',
              icon: Icons.add_rounded,
              onTap: () => context.push('/term?new=1'),
            ),
            if (plan.terms.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Text(
                  'No terms yet.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            section('Now', now),
            section('Coming up', upcoming),
            section('Past', past),
          ],
        ),
      ),
    );
  }
}

class _TermCard extends StatelessWidget {
  const _TermCard({
    required this.term,
    required this.courses,
    required this.viewing,
    required this.week,
    required this.onTap,
    required this.onEdit,
  });

  final Term term;
  final int courses;
  final bool viewing;
  final int? week;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final dates =
        '${monthShort[term.start.month - 1]} ${term.start.day}, ${term.start.year} – '
        '${monthShort[term.end.month - 1]} ${term.end.day}, ${term.end.year}';
    final meta = [
      '$courses course${courses == 1 ? '' : 's'}',
      if (week != null)
        'week ${week!.clamp(1, term.weekCount)} of ${term.weekCount}',
    ].join(' · ');
    return SoftCard(
      onTap: onTap,
      outline: viewing ? AppColors.accent : null,
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      semanticLabel: '${term.name}, $dates, $meta${viewing ? ', viewing' : ''}',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(term.name, style: heading(16))),
                    if (viewing) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Viewing',
                          style: TextStyle(
                            color: AppColors.accentText,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  dates,
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
                Text(
                  meta,
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit ${term.name}',
            onPressed: onEdit,
            icon: Icon(Icons.edit_outlined, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

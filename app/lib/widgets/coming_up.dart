import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/planner.dart';
import '../providers/library_provider.dart';
import '../providers/planner_provider.dart';
import '../services/reminders.dart';
import '../theme/app_colors.dart';
import 'prepd_ui.dart';

/// What the bell opens: your next reminders, grouped by day. Tapping one
/// opens its deadline (or Study for a focus session).
Future<void> showComingUp(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => const _ComingUp(),
  );
}

class _ComingUp extends ConsumerWidget {
  const _ComingUp();

  String _group(DateTime at, DateTime now) {
    final days = daysBetween(now, at);
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    return dayLabel(at);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final on = ref.watch(settingsProvider.select((s) => s.remindersOn));
    final lib = ref.watch(libraryProvider);
    final plan = ref.watch(plannerProvider);
    final next = planReminders(
      plan,
      (id) => lib.topic(id)?.code,
      now,
      limit: 15,
    );
    final colorOf = <String, Color>{
      for (final d in plan.deadlines)
        '/deadline/${d.id}': d.type.colors(light: AppColors.isLight).$2,
    };
    final focusColor = ItemType.focus.colors(light: AppColors.isLight).$2;

    final children = <Widget>[];
    String? group;
    for (final r in next) {
      final g = _group(r.at, now);
      if (g != group) {
        group = g;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Text(
              g,
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        );
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: AppColors.fill,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.pop(context);
                if (r.route == '/study') {
                  context.go('/study');
                } else {
                  context.push(r.route);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colorOf[r.route] ?? focusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, style: heading(14.5)),
                          Text(
                            'Reminds you at ${hm(r.at)} · ${r.body}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Row(
              children: [
                Expanded(child: Text('Coming up', style: heading(22))),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    context.go('/settings');
                  },
                  child: const Text('Settings'),
                ),
              ],
            ),
            Text(
              on
                  ? 'Your next reminders. Tap one to open it.'
                  : 'Reminders are off, so none of these will notify you.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            if (!on) ...[
              const SizedBox(height: 10),
              BigButton(
                label: 'Turn reminders on',
                onTap: () => ref
                    .read(settingsProvider.notifier)
                    .update((s) => s.copyWith(remindersOn: true)),
              ),
            ],
            if (next.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(
                  'Nothing coming up. Reminders appear here once you add deadlines with reminder times.',
                  style: TextStyle(color: AppColors.muted, height: 1.4),
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

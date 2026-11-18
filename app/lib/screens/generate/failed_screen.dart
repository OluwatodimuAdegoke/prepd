import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Generation didn't finish. Slides are safe and no credit was used.
class FailedScreen extends ConsumerWidget {
  const FailedScreen({super.key, required this.topicId, this.reason});

  final String topicId;

  /// What the server said went wrong; null for the simulated failure.
  final String? reason;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final topic = lib.topic(topicId);
    final waiting = lib.waitingFor(topicId).length;
    final left = ref.watch(settingsProvider.select((s) => s.notesLeft));
    final facts = [
      ('All $waiting slides are safe', 'Nothing was deleted from the topic.'),
      ('No note credit used', 'You still have $left left this month.'),
      if (reason == null)
        (
          'We’ll retry by ourselves',
          'When you’re back online, we pick up where we stopped.',
        ),
    ];
    return Scaffold(
      body: SafeArea(
        child: ScrollFill(
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back,
                  label: 'Back to topic',
                  onTap: () => context.pop(),
                ),
                Expanded(
                  child: Text(
                    topic?.code ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
            const SizedBox(height: 28),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                reason == null ? Icons.wifi_off : Icons.error_outline,
                color: AppColors.accent,
                size: 32,
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text('We couldn’t finish\nthis note', style: display(30)),
            ),
            const SizedBox(height: 10),
            Text(
              reason ??
                  'The connection dropped while we were rebuilding visuals (step 3 of 4).',
              style: TextStyle(color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 20),
            AppCard(
              child: Column(
                children: [
                  for (final (title, body) in facts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: AppColors.ink,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: AppColors.ground,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  body,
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
            const Spacer(),
            PillButton(
              label: 'Try again now',
              onTap: () {
                ref
                    .read(settingsProvider.notifier)
                    .update((s) => s.copyWith(simulateFailure: false));
                context.pushReplacement('/generating/$topicId');
              },
            ),
            const SizedBox(height: 10),
            PillButton(
              label: 'Back to topic',
              style: PillStyle.outline,
              onTap: () => context.pop(),
            ),
          ],
        ),
      ),
    );
  }
}

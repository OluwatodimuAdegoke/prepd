import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// First launch: what the app does in three steps.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final steps = [
      (
        Icons.event_available_rounded,
        'Every deadline in one place',
        'Type in your classes or snap the syllabus. Reminders before each one.',
      ),
      (
        Icons.edit_note_rounded,
        'Notes for each course',
        'Write them yourself, or snap the slides and get a note to edit.',
      ),
      (
        Icons.timer_outlined,
        'Focus that counts',
        'A study timer: flip the phone face down to start.',
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: ScrollFill(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Text('Prepd', style: display(16, color: AppColors.accent)),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Every class,\n'),
                    TextSpan(
                      text: 'prepped.',
                      style: TextStyle(color: AppColors.accentText),
                    ),
                  ],
                ),
                style: display(42),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Your deadlines, notes and study time for every course, in one app.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 16,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            for (final (icon, title, body) in steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  radius: 18,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, color: AppColors.accentText),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              body,
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Spacer(),
            PillButton(
              label: 'Get started',
              height: 56,
              onTap: () => context.push('/sign-in'),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => context.push('/sign-in'),
                child: Text(
                  'I already have an account',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

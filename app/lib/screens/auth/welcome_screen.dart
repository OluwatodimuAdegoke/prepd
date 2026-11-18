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
        '1',
        'Snap into a topic',
        'Shoot slides during class. They stay in the app.',
        true,
      ),
      (
        '2',
        'Generate the note',
        'One tap when you’re done. Charts come out editable.',
        false,
      ),
      (
        '3',
        'Study and keep it light',
        'Flashcards, a summary, and no full camera roll.',
        false,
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
                    const TextSpan(text: 'Snap the slides.\n'),
                    TextSpan(
                      text: 'Keep the notes.',
                      style: TextStyle(color: AppColors.accentText),
                    ),
                  ],
                ),
                style: display(42),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Turn slide photos into a real note, with tables, code and diagrams you can edit and every line linked to its slide.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 16,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            for (final (n, title, body, first) in steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  radius: 18,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: first ? AppColors.accent : AppColors.fill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          n,
                          style: display(
                            17,
                            color: first
                                ? AppColors.onAccent
                                : AppColors.accent,
                          ),
                        ),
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

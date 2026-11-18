import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/sample_semester.dart';
import '../../providers/library_provider.dart';
import '../../services/reminders.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../theme/palettes.dart';
import '../../widgets/common.dart';
import '../../widgets/main_shell.dart';

/// Account, plan, storage, accessibility and developer switches.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final set = ref.read(settingsProvider.notifier).update;
    final slides = ref.watch(libraryProvider.select((l) => l.slides.length));
    final used = 5 - s.notesLeft;
    final user = ref.watch(currentUserProvider).value;
    final name = displayName(user);
    final palette = ref.watch(paletteProvider);

    Widget group(String title, List<Widget> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: SectionLabel(title),
          ),
          Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, r) in rows.indexed) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.border),
                  r,
                ],
              ],
            ),
          ),
        ],
      ),
    );

    Widget row(
      String label, {
      String? value,
      VoidCallback? onTap,
      Color? color,
    }) => ListTile(
      title: Text(label, style: TextStyle(color: color)),
      trailing: value == null
          ? Icon(Icons.chevron_right, color: AppColors.muted)
          : Text(value, style: TextStyle(color: AppColors.muted)),
      onTap: onTap ?? () {},
    );

    Widget toggle(
      String label,
      bool on,
      ValueChanged<bool> change, {
      String? sub,
    }) => SwitchListTile(
      title: Text(label),
      subtitle: sub == null
          ? null
          : Text(sub, style: TextStyle(color: AppColors.muted)),
      value: on,
      onChanged: change,
      activeThumbColor: AppColors.onAccent,
      activeTrackColor: AppColors.accent,
    );

    return Scaffold(
      // The nav bar already pads the bottom (extendBody), so only the top here.
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, navClearance),
          children: [
            Row(
              children: [
                if (context.canPop()) ...[
                  CircleIconButton(
                    icon: Icons.arrow_back,
                    label: 'Back',
                    onTap: () => context.pop(),
                  ),
                  const SizedBox(width: 12),
                ],
                Semantics(
                  header: true,
                  child: Text('Profile', style: display(26)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.accent,
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: TextStyle(
                        color: AppColors.onAccent,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (user?.email case final email?)
                          Text(
                            email,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit your name',
                    onPressed: () => _editName(context, ref, name),
                    icon: Icon(Icons.edit_outlined, color: AppColors.muted),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.fill,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      'Free',
                      style: TextStyle(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              color: AppColors.ink,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$used of 5 notes this month',
                          style: TextStyle(
                            color: AppColors.ground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'Resets on the 1st',
                        style: TextStyle(color: AppColors.faint, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: used / 5,
                      minHeight: 8,
                      color: AppColors.accent,
                      backgroundColor: AppColors.border,
                      semanticsLabel: 'Notes used this month',
                    ),
                  ),
                  const SizedBox(height: 12),
                  PillButton(
                    label: 'See plans',
                    height: 44,
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Plans and prices are still being set'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            group('Notes and storage', [
              toggle(
                'Ask what to keep after generating',
                s.askAfterGenerating,
                (v) => set((x) => x.copyWith(askAfterGenerating: v)),
              ),
              row(
                'Storage',
                value: '${(slides * 0.1).toStringAsFixed(1)} MB of 1 GB',
              ),
            ]),
            group('Reminders', [
              toggle(
                'Deadline and focus reminders',
                s.remindersOn,
                (v) => set((x) => x.copyWith(remindersOn: v)),
                sub: 'Set the times on each deadline',
              ),
              row(
                'Send a test reminder',
                onTap: () async {
                  final r = ref.read(remindersProvider);
                  await r.init((route) => context.push(route));
                  await r.askPermission();
                  await r.showNow(
                    'Reminders are on',
                    'You’ll get deadline and focus reminders like this one.',
                  );
                },
              ),
            ]),
            group('Display and accessibility', [
              row(
                'Appearance',
                value: palette.label,
                onTap: () => _showAppearance(context, ref),
              ),
              toggle(
                'High contrast',
                s.highContrast,
                (v) => set((x) => x.copyWith(highContrast: v)),
              ),
              toggle(
                'Larger text',
                s.largerText,
                (v) => set((x) => x.copyWith(largerText: v)),
              ),
              row('Read notes aloud', value: 'System voice'),
            ]),
            group('Account', [
              row('Signed-in devices', value: '1'),
              row('Export my data'),
              row(
                'Sign out',
                onTap: () => ref.read(authProvider.notifier).signOut(),
              ),
            ]),
            group('For testing', [
              row(
                'Fill with sample data',
                value: '5 courses',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Adding a sample semester…')),
                  );
                  await fillSampleSemester(ref);
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Added 5 courses, deadlines, notes and focus sessions',
                      ),
                    ),
                  );
                },
              ),
              row(
                'Remove sample data',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await removeSampleSemester(ref);
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Sample data removed; your own data stays'),
                    ),
                  );
                },
              ),
              toggle(
                'Make the next generation fail',
                s.simulateFailure,
                (v) => set((x) => x.copyWith(simulateFailure: v)),
                sub: 'Shows the error screen',
              ),
              row(
                'Reset notes left',
                value: '${s.notesLeft}',
                onTap: () => set((x) => x.copyWith(notesLeft: 5)),
              ),
            ]),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (d) => AlertDialog(
                  backgroundColor: AppColors.surface,
                  title: const Text('Delete your account?'),
                  content: const Text(
                    'Your notes, slides and settings are deleted within 30 days. This can’t be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(d);
                        ref.read(authProvider.notifier).signOut();
                      },
                      child: Text(
                        'Delete',
                        style: TextStyle(color: AppColors.danger),
                      ),
                    ),
                  ],
                ),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Delete account',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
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

/// The six palettes shared with Wallo, each shown as a mini card.
/// The palette picker as a sheet, like Wallo's Appearance sheet.
void _showAppearance(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Appearance', style: display(22)),
              const SizedBox(height: 4),
              Text(
                'The same palettes as Wallo.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              _PalettePicker(
                selected: ref.watch(paletteProvider),
                onSelect: ref.read(paletteProvider.notifier).select,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PalettePicker extends StatelessWidget {
  const _PalettePicker({required this.selected, required this.onSelect});

  final PaletteKey selected;
  final ValueChanged<PaletteKey> onSelect;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
      children: [
        for (final key in PaletteKey.values)
          () {
            final p = AppPalette.of(key);
            final on = key == selected;
            return Semantics(
              button: true,
              selected: on,
              label: '${key.label} palette',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onSelect(key),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: on ? AppColors.accentText : AppColors.border,
                      width: on ? 2.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.all(6),
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            width: 26,
                            height: 6,
                            decoration: BoxDecoration(
                              color: p.ink,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final c in [p.surface, p.raised, p.series2])
                            Container(
                              width: 12,
                              height: 12,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.line),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        key.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

Future<void> _editName(
  BuildContext context,
  WidgetRef ref,
  String current,
) async {
  final controller = TextEditingController(
    text: current.contains('@') ? '' : current,
  );
  final name = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Your name'),
      content: TextField(
        key: const ValueKey('name-field'),
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(hintText: 'First and last name'),
        onSubmitted: (v) => Navigator.pop(dialog, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (name == null || name.trim().isEmpty) return;
  await ref.read(authProvider.notifier).updateName(name);
}

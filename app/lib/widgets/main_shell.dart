import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../models/planner.dart';
import '../providers/focus_timer.dart';
import '../providers/library_provider.dart';
import '../providers/planner_provider.dart';
import '../theme/app_colors.dart';
import 'prepd_ui.dart';

/// Bottom padding a tab screen needs so its last item clears the nav.
const navClearance = 112.0;

class NavItem {
  const NavItem(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Same order as the router's branches.
const navItems = [
  NavItem('Today', Icons.home_rounded),
  NavItem('Courses', Icons.menu_book_rounded),
  NavItem('Calendar', Icons.calendar_month_rounded),
  NavItem('Study', Icons.style_rounded),
  NavItem('Profile', Icons.person_rounded),
];

/// The five tabs. The active one rises into a coral bubble sitting in a
/// notch of the bar. Adding things lives in each tab's header.
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Flip to focus only listens on the Study tab (or mid-session).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(focusTimerProvider.notifier)
          .setStudyVisible(shell.currentIndex == 3);
    });
    return Scaffold(
      extendBody: true,
      body: shell,
      // Study in landscape is a full-screen focus view: no nav there.
      bottomNavigationBar:
          shell.currentIndex == 3 &&
              MediaQuery.orientationOf(context) == Orientation.landscape
          ? null
          : BubbleNavBar(
              currentIndex: shell.currentIndex,
              onTap: (i) =>
                  shell.goBranch(i, initialLocation: i == shell.currentIndex),
            ),
    );
  }
}

/// Where each tab lives, in nav order.
const tabPaths = ['/', '/courses', '/calendar', '/study', '/settings'];

/// An inner page (a course, a deadline, slides, search) with the nav bar
/// still showing under it. Tapping a tab goes straight to that tab, so a
/// long trail of Back steps collapses into one tap.
class WithNav extends StatelessWidget {
  const WithNav({super.key, required this.tab, required this.child});

  /// The tab to highlight: where this page belongs.
  final int tab;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // This Scaffold already shrinks for the keyboard, so the page inside
    // mustn't shrink again (it would end up with no height and draw
    // nothing). The nav bar steps aside while typing.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: MediaQuery.removeViewInsets(
              context: context,
              removeBottom: true,
              child: Builder(
                builder: (context) => MediaQuery.removePadding(
                  context: context,
                  removeBottom: !typing,
                  child: child,
                ),
              ),
            ),
          ),
          if (!typing)
            BubbleNavBar(
              currentIndex: tab,
              onTap: (i) => context.go(tabPaths[i]),
            ),
        ],
      ),
    );
  }
}

/// Where Snap puts slides right now: the course whose class is on, else
/// Unsorted.
String snapTarget(WidgetRef ref) {
  final inClass = ref.read(plannerProvider).classAt(DateTime.now());
  if (inClass != null && ref.read(libraryProvider).topic(inClass) != null) {
    return inClass;
  }
  return Topic.inboxId;
}

void snapNow(BuildContext context, WidgetRef ref) =>
    context.push('/snap/${snapTarget(ref)}');

/// One button inside a [HeaderCapsule].
class CapsuleAction {
  const CapsuleAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = false,
    this.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// A small coral dot (e.g. something due today).
  final bool badge;
  final Key? key;
}

/// A tab's header buttons in one rounded capsule: plain icons, a divider,
/// then a coral + circle on the right.
class HeaderCapsule extends StatelessWidget {
  const HeaderCapsule({
    super.key,
    this.actions = const [],
    required this.addLabel,
    required this.onAdd,
    this.addKey,
  });

  final List<CapsuleAction> actions;
  final String addLabel;
  final VoidCallback onAdd;
  final Key? addKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(99),
        boxShadow: AppColors.softShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in actions)
            Tooltip(
              message: a.label,
              child: Semantics(
                button: true,
                label: a.label,
                excludeSemantics: true,
                child: InkResponse(
                  key: a.key,
                  onTap: a.onTap,
                  radius: 22,
                  child: SizedBox(
                    width: 42,
                    height: 40,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(a.icon, size: 22, color: AppColors.ink),
                        if (a.badge)
                          Positioned(
                            top: 8,
                            right: 9,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.surface,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (actions.isNotEmpty)
            Container(
              width: 1,
              height: 22,
              margin: const EdgeInsets.only(left: 2, right: 6),
              color: AppColors.border,
            ),
          Tooltip(
            message: addLabel,
            child: Semantics(
              button: true,
              label: addLabel,
              excludeSemantics: true,
              child: Material(
                key: addKey,
                color: AppColors.accent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onAdd,
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      Icons.add_rounded,
                      size: 24,
                      color: AppColors.onAccent,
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

/// Starts a blank note: in the course whose class is on now, else the one
/// you pick (or [topicId] when you're already in a course).
Future<void> startNewNote(
  BuildContext context,
  WidgetRef ref, {
  String? topicId,
}) async {
  final lib = ref.read(libraryProvider);
  var id = topicId;
  if (id == null) {
    final now = snapTarget(ref);
    if (now != Topic.inboxId) id = now;
  }
  if (id == null) {
    final courses = [
      for (final t in lib.topics)
        if (!t.isInbox) t,
    ];
    if (courses.isEmpty) {
      context.push('/course/add');
      return;
    }
    id = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text('New note for', style: heading(18)),
              const SizedBox(height: 8),
              for (final t in courses)
                ListTile(
                  leading: CourseTile(topic: t, size: 36),
                  title: Text(t.code),
                  subtitle: Text(t.name),
                  onTap: () => Navigator.pop(sheet, t.id),
                ),
            ],
          ),
        ),
      ),
    );
  }
  if (id == null || !context.mounted) return;
  final note = ref.read(libraryProvider.notifier).newNote(id);
  context.push('/note/${note.id}');
}

Future<void> showQuickAdd(BuildContext context, WidgetRef ref) {
  final target = snapTarget(ref);
  final topic = ref.read(libraryProvider).topic(target);
  final inClass = target != Topic.inboxId;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (sheet) {
      void go(void Function() action) {
        Navigator.pop(sheet);
        action();
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SoftCard(
                color: AppColors.accent,
                onTap: () => go(() => startNewNote(context, ref)),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.onAccent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.edit_note_rounded,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New note',
                            style: heading(17, color: AppColors.onAccent),
                          ),
                          Text(
                            inClass
                                ? 'In ${topic?.code}, in class now'
                                : 'Pick the course, then write',
                            style: TextStyle(
                              color: AppColors.onAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              _QuickRow(
                type: ItemType.exam,
                title: 'Add a deadline',
                subtitle: 'Assignment, exam, quiz, reading or task',
                onTap: () => go(() => context.push('/deadline/new')),
              ),
              _QuickRow(
                type: ItemType.focus,
                title: 'Start focus',
                subtitle: 'Timer for a course or exam',
                onTap: () => go(() => context.go('/study')),
              ),
              _QuickRow(
                type: ItemType.reading,
                icon: Icons.photo_camera_outlined,
                title: 'Snap slides',
                subtitle: inClass
                    ? 'Into ${topic?.code}; make a note from them later'
                    : 'Into Unsorted; make a note from them later',
                onTap: () => go(() => context.push('/snap/$target')),
              ),
              _QuickRow(
                type: ItemType.classSession,
                title: 'Add a course',
                subtitle: 'Type it in, or fill it from the syllabus',
                onTap: () => go(() => context.push('/course/add')),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({
    required this.type,
    this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final ItemType type;
  final IconData? icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            TypeTile(type: type, icon: icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: heading(15.5)),
                  Text(
                    subtitle,
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// The floating bar. The selected tab's icon becomes a coral bubble that
/// sits in a smooth notch; its label is bold underneath.
class BubbleNavBar extends StatelessWidget {
  const BubbleNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _barTop = 24.0;
  static const _height = 80.0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              // Even slots across the whole bar.
              final slot = w / navItems.length;
              double cx(int i) => slot * (i + 0.5);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: cx(currentIndex)),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      builder: (_, x, _) => CustomPaint(
                        painter: _NotchPainter(
                          cx: x,
                          top: _barTop,
                          fill: AppColors.nav,
                          shadow: AppColors.isLight
                              ? const Color(0x14142028)
                              : const Color(0x55000000),
                        ),
                      ),
                    ),
                  ),
                  for (var i = 0; i < navItems.length; i++)
                    Positioned(
                      left: cx(i) - slot / 2,
                      width: slot,
                      top: 0,
                      bottom: 0,
                      child: _Tab(
                        key: ValueKey('nav-${navItems[i].label}'),
                        item: navItems[i],
                        selected: i == currentIndex,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: selected ? 0 : 30,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: selected ? 48 : 32,
                height: selected ? 48 : 32,
                decoration: BoxDecoration(
                  color: selected ? AppColors.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.icon,
                  size: 22,
                  color: selected ? AppColors.onAccent : AppColors.muted,
                ),
              ),
            ),
            Positioned(
              top: 60,
              left: 0,
              right: 0,
              child: Text(
                item.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppColors.ink : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded bar whose top edge dips around the bubble at [cx].
class _NotchPainter extends CustomPainter {
  _NotchPainter({
    required this.cx,
    required this.top,
    required this.fill,
    required this.shadow,
  });

  final double cx;
  final double top;
  final Color fill;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // The bar, with a round cut-out the bubble sits in (a ring of the
    // background shows around it). Works for the end tabs too.
    final bar = Path()
      ..addRRect(RRect.fromLTRBR(0, top, w, h, const Radius.circular(22)));
    final cut = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, top), radius: 30));
    final path = Path.combine(PathOperation.difference, bar, cut);
    canvas.drawShadow(path, shadow, 8, false);
    canvas.drawPath(path, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_NotchPainter old) => old.cx != cx || old.fill != fill;
}

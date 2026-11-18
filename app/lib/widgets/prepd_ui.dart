import 'package:flutter/material.dart';

import '../models/models.dart';
import '../models/planner.dart';
import '../theme/app_colors.dart';

/// Building blocks of Prepd's look: soft cards on a shadow (no borders),
/// square-ish icon buttons, pastel type tiles, text tabs, coral buttons and
/// the dashed timeline.

TextStyle heading(double size, {Color? color, FontWeight? weight}) => TextStyle(
  fontSize: size,
  fontWeight: weight ?? FontWeight.w800,
  letterSpacing: size >= 24 ? -0.8 : -0.3,
  height: 1.12,
  color: color ?? AppColors.ink,
);

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.radius = 22,
    this.outline,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;

  /// A thin ring, e.g. amber for "check this".
  final Color? outline;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: outline == null
          ? BorderSide.none
          : BorderSide(color: outline!, width: 1.5),
    );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: AppColors.softShadow,
      ),
      child: Material(
        color: color ?? AppColors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (semanticLabel == null) return card;
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      excludeSemantics: true,
      child: card,
    );
  }
}

/// 48 px rounded-square icon button on a soft card.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.badge = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: 48,
          child: SoftCard(
            onTap: onTap,
            radius: 16,
            padding: EdgeInsets.zero,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 22, color: AppColors.ink),
                if (badge)
                  Positioned(
                    top: 12,
                    right: 13,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The pastel tile for a kind of item (class, exam, reading…).
class TypeTile extends StatelessWidget {
  const TypeTile({super.key, required this.type, this.size = 46, this.icon});

  final ItemType type;
  final double size;

  /// A different icon on the type's colours.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = type.colors(light: AppColors.isLight);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.33),
      ),
      child: Icon(icon ?? type.icon, size: size * 0.48, color: fg),
    );
  }
}

/// A course's colour square with its short code ("MAT").
class CourseTile extends StatelessWidget {
  const CourseTile({super.key, required this.topic, this.size = 46});

  final Topic topic;
  final double size;

  String get short {
    final first = topic.code.trim().split(RegExp(r'\s+')).first;
    if (first.isEmpty) return topic.initials;
    return first.length > 4 ? first.substring(0, 4) : first;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: topic.color,
        borderRadius: BorderRadius.circular(size * 0.33),
      ),
      child: Text(
        short.toUpperCase(),
        maxLines: 1,
        style: TextStyle(
          color: AppColors.onTopic,
          fontSize: size * 0.24,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Big text tabs: the selected one bright, the rest faint.
class TextTabs extends StatelessWidget {
  const TextTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.size = 20,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 22,
      children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            selected: i == selected,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelect(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  labels[i],
                  style: heading(
                    size,
                    color: i == selected ? AppColors.ink : AppColors.faint,
                    weight: i == selected ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tabs with a coral underline (Course page, Calendar days).
class UnderlineTabs extends StatelessWidget {
  const UnderlineTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.sublabels,
  });

  final List<String> labels;
  final List<String>? sublabels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      children: [
                        Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: i == selected
                                ? AppColors.ink
                                : AppColors.muted,
                          ),
                        ),
                        if (sublabels != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            sublabels![i],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        FractionallySizedBox(
                          widthFactor: 0.56,
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i == selected
                                  ? AppColors.accent
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ],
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

/// The main (coral) button, or the quiet card-coloured one.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.primary = true,
    this.expand = true,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.onAccent : AppColors.ink;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: primary ? AppColors.accentGlow : AppColors.softShadow,
        ),
        child: Material(
          color: primary ? AppColors.accent : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 58),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small toggle chip (reminders, lengths): coral when on.
class ToggleChip extends StatelessWidget {
  const ToggleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? AppColors.accent.withValues(alpha: 0.16)
            : AppColors.fill,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.accentText : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum RailState { done, now, future }

/// The timeline's left rail for one row: a dot, a line above and below.
/// Solid coral up to now, dashed grey after.
class TimelineRail extends StatelessWidget {
  const TimelineRail({
    super.key,
    required this.state,
    this.first = false,
    this.last = false,
    this.dotTop = 26,
  });

  final RailState state;
  final bool first;
  final bool last;
  final double dotTop;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      child: CustomPaint(
        painter: _RailPainter(
          state: state,
          first: first,
          last: last,
          dotTop: dotTop,
          accent: AppColors.accent,
          faint: AppColors.faint,
          ground: AppColors.ground,
        ),
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.state,
    required this.first,
    required this.last,
    required this.dotTop,
    required this.accent,
    required this.faint,
    required this.ground,
  });

  final RailState state;
  final bool first;
  final bool last;
  final double dotTop;
  final Color accent;
  final Color faint;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final cy = dotTop + 6;
    void line(double y1, double y2, bool solid) {
      final p = Paint()
        ..color = solid ? accent : faint
        ..strokeWidth = 2;
      if (solid) {
        canvas.drawLine(Offset(x, y1), Offset(x, y2), p);
        return;
      }
      for (var y = y1; y < y2; y += 9) {
        canvas.drawLine(Offset(x, y), Offset(x, (y + 5).clamp(y1, y2)), p);
      }
    }

    // Rows sit 12 px apart; the lines run into the gaps so they join.
    if (!first) line(-12, cy - 7, state != RailState.future);
    if (!last) line(cy + 7, size.height + 12, state == RailState.done);
    final dot = Paint()
      ..color = state == RailState.future
          ? Colors.transparent
          : (state == RailState.now ? ground : accent);
    canvas.drawCircle(Offset(x, cy), 5.5, dot);
    canvas.drawCircle(
      Offset(x, cy),
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = state == RailState.future ? faint : accent,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.state != state || old.first != first || old.last != last;
}

/// "9:00", "23:59" — 24-hour clock, like the designs.
String hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Tue, Nov 24".
String dayLabel(DateTime d) =>
    '${weekdayShort[d.weekday - 1]}, ${monthShort[d.month - 1]} ${d.day}';

/// "Tonight", "Tomorrow", "Fri", "in 6 days", "Dec 17".
String whenLabel(DateTime due, DateTime now) {
  final days = daysBetween(now, due);
  if (days < 0) return 'Overdue';
  if (days == 0) return due.hour >= 18 ? 'Tonight' : 'Today ${hm(due)}';
  if (days == 1) return 'Tomorrow';
  if (days < 7) return weekdayShort[due.weekday - 1];
  if (days < 14) return 'in $days days';
  return '${monthShort[due.month - 1]} ${due.day}';
}

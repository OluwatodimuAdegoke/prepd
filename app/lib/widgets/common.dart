import 'package:flutter/material.dart';
import 'slide_image.dart';

import '../models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

final _months = [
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

/// "Today", "Yesterday" or "Nov 4".
String shortDate(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${_months[d.month - 1]} ${d.day}';
}

String clockTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String longDate(DateTime d) {
  final days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${days[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
}

/// A full-height column that scrolls instead of overflowing when the text
/// is large. Spacers inside still push content apart on tall screens.
class ScrollFill extends StatelessWidget {
  const ScrollFill({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(20),
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: box.maxHeight - padding.vertical,
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: crossAxisAlignment,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// 48×48 rounded-square icon button with a label for screen readers
/// (the same shape as the new screens' SquareIconButton).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: filled ? AppColors.softShadow : null,
          ),
          child: Material(
            color: filled ? AppColors.surface : Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 48,
                child: Icon(icon, size: 22, color: AppColors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum PillStyle { accent, light, outline, surface }

/// The app's button: a full-round pill.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.style = PillStyle.accent,
    this.icon,
    this.height = 52,
    this.trailing,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onTap;
  final PillStyle style;
  final IconData? icon;
  final double height;
  final String? trailing;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (style) {
      PillStyle.accent => (AppColors.accent, AppColors.onAccent, null),
      PillStyle.light => (AppColors.ink, AppColors.ground, null),
      PillStyle.outline => (
        Colors.transparent,
        AppColors.ink,
        AppColors.borderStrong,
      ),
      PillStyle.surface => (AppColors.surface, AppColors.ink, AppColors.border),
    };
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
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg.withValues(alpha: 0.8),
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ],
    );
    return SizedBox(
      height: height,
      child: Material(
        color: bg,
        shape: StadiumBorder(
          side: border == null ? BorderSide.none : BorderSide(color: border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Rounded square with a topic's initials in its color.
class TopicBadge extends StatelessWidget {
  const TopicBadge({super.key, required this.topic, this.size = 44});

  final Topic topic;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: topic.color,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        alignment: Alignment.center,
        child: Text(
          topic.initials,
          style: display(size * 0.33, color: AppColors.onTopic),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color});

  final String text;

  /// Defaults to the palette's muted text color.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: color ?? AppColors.muted,
        ),
      ),
    );
  }
}

/// Small chip naming a source slide ("S7"); opens it when tapped.
class SourceChip extends StatelessWidget {
  const SourceChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Show source, slide ${label.replaceAll('S', '')}',
      child: Material(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ExcludeSemantics(
              child: Text(
                label,
                style: TextStyle(
                  color: AppColors.ground,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A drawn stand-in for a slide photo until real images exist.
class SlideThumb extends StatelessWidget {
  const SlideThumb({
    super.key,
    required this.kind,
    this.number,
    this.highlight,
  });

  final SlideKind kind;
  final int? number;

  /// Region to outline, as fractions (left, top, right, bottom).
  final List<double>? highlight;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final pad = w * 0.08;
          return Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(w * 0.07),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(w * 0.55, w * 0.04, AppColors.paperInk),
                      SizedBox(height: w * 0.05),
                      Expanded(child: _body(w)),
                    ],
                  ),
                ),
                if (highlight != null)
                  Positioned(
                    left: highlight![0] * w,
                    top: highlight![1] * w * 0.75,
                    width: (highlight![2] - highlight![0]) * w,
                    height: (highlight![3] - highlight![1]) * w * 0.75,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.accent, width: 3),
                        borderRadius: BorderRadius.circular(6),
                        color: AppColors.accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                if (number != null)
                  Positioned(
                    right: w * 0.04,
                    bottom: w * 0.03,
                    child: Text(
                      '$number',
                      style: TextStyle(
                        fontSize: (w * 0.09).clamp(10.5, 16),
                        fontWeight: FontWeight.w700,
                        color: AppColors.paperInk,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _bar(double w, double h, Color c) => Container(
    width: w,
    height: h.clamp(3, 10),
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
  );

  Widget _body(double w) {
    switch (kind) {
      case SlideKind.chart:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.06),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final f in [0.9, 0.4, 0.62])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: w * 0.025),
                    child: FractionallySizedBox(
                      heightFactor: f,
                      alignment: Alignment.bottomCenter,
                      child: Container(color: AppColors.paperChart),
                    ),
                  ),
                ),
            ],
          ),
        );
      case SlideKind.diagram:
        Widget box(bool hi) => Expanded(
          child: Container(
            height: w * 0.14,
            decoration: BoxDecoration(
              color: hi ? const Color(0xFFF5D08A) : null,
              border: Border.all(color: AppColors.paperInk, width: 1.5),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
        Widget link() =>
            Container(width: w * 0.05, height: 1.5, color: AppColors.paperInk);
        return Center(
          child: Row(
            children: [box(false), link(), box(true), link(), box(false)],
          ),
        );
      case SlideKind.text:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final f in [0.9, 0.76, 0.84, 0.55]) ...[
              _bar(w * f * 0.84, w * 0.025, AppColors.paperLine),
              SizedBox(height: w * 0.045),
            ],
          ],
        );
    }
  }
}

/// White-on-dark rounded card used across screens.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.border,
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  /// Defaults to the palette's surface color.
  final Color? color;

  /// No outline unless given (cards sit on a soft shadow instead).
  final BorderSide? border;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ?? BorderSide.none,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: color == null ? AppColors.softShadow : null,
      ),
      child: Material(
        color: color ?? AppColors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Bottom sheet that shows the slide a block came from.
Future<void> showSourceSheet(
  BuildContext context, {
  required String topicCode,
  required SourceRef source,
  required KeepChoice keep,
  SlideKind kind = SlideKind.chart,

  /// The real slide, when known, so its photo shows instead of a drawing.
  Slide? slide,
}) {
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Slide ${source.slide}', style: display(22)),
            const SizedBox(height: 4),
            Text(topicCode, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            switch (keep) {
              KeepChoice.slides =>
                slide == null
                    ? SlideThumb(kind: kind, highlight: source.region)
                    : SlideImage(slide: slide, highlight: source.region),
              KeepChoice.textOnly => AppCard(
                color: AppColors.fill,
                child: const Text(
                  'Text only is on for this note, so the slide image was not kept. '
                  'The slide’s words are kept and searchable.',
                  style: TextStyle(height: 1.5),
                ),
              ),
              KeepChoice.noteOnly => AppCard(
                color: AppColors.fill,
                child: const Text(
                  'Source removed. You chose to keep only the note.',
                ),
              ),
            },
            const SizedBox(height: 12),
            Text(
              'The highlighted area is where this block was read from.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    ),
  );
}

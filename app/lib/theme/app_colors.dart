import 'package:flutter/material.dart';

import 'palettes.dart';

/// Named colors for screens, read from the current palette
/// ([AppPalette.current]). Changing palette rebuilds the whole app, so
/// every getter returns the new color on the next frame.
abstract final class AppColors {
  static AppPalette get _p => AppPalette.current;

  static Color get ground => _p.bg;
  static Color get surface => _p.surface;
  static Color get border => _p.line;
  static Color get borderStrong => Color.lerp(_p.line, _p.muted, 0.3)!;
  static Color get fill => _p.raised;
  static Color get nav => _p.nav;

  static Color get ink => _p.text;
  static Color get muted => _p.muted;
  static Color get faint => Color.lerp(_p.muted, _p.bg, 0.35)!;

  /// Main actions and chart bars. Text on it uses [onAccent].
  static Color get accent => _p.accent;

  /// The accent when it is the text color itself (links, active tab).
  static Color get accentText => _p.accentText;
  static Color get onAccent => _p.ink;

  /// Second chart series; drawn dashed or outlined so color is never the
  /// only difference.
  static Color get series2 => _p.series2;
  static Color get danger => _p.overText;

  static bool get isLight => _p.isLight;

  /// Prepd's cards float on a soft shadow instead of a border.
  static List<BoxShadow> get softShadow => [
    BoxShadow(
      color: isLight ? const Color(0x14142028) : const Color(0x61000000),
      blurRadius: 26,
      offset: const Offset(0, 10),
    ),
  ];

  /// The glow under accent buttons.
  static List<BoxShadow> get accentGlow => [
    BoxShadow(
      color: _p.accent.withValues(alpha: 0.32),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];

  /// Slides themselves stay paper-colored, like the real thing.
  static const paper = Color(0xFFF4F1EA);
  static const paperInk = Color(0xFF2B3550);
  static const paperLine = Color(0xFF8A93A8);
  static const paperChart = Color(0xFF3D63C9);

  /// Colors a topic can pick, the same in every palette. Text on them is
  /// always [onTopic].
  static const topicColors = [
    Color(0xFF3FD9B0),
    Color(0xFF9FB4FF),
    Color(0xFFF2C26B),
    Color(0xFFE6A1F0),
    Color(0xFFFFB38A),
    Color(0xFF8BE39B),
  ];
  static const onTopic = Color(0xFF0E1014);
}

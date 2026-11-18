import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/prefs.dart';

/// The palettes. Coral Night (dark) is Prepd's default and Coral Day its
/// light twin; the Wallo palettes stay as options in Settings › Appearance.
enum PaletteKey {
  coral('Coral Night'),
  coralDay('Coral Day'),
  ocean('Ocean Citrus'),
  plum('Plum & Peach'),
  sunset('Sunset Pop'),
  paper('Paper & Ink'),
  mono('Black & White'),
  mint('Midnight Mint');

  const PaletteKey(this.label);
  final String label;
}

/// Every color a screen uses. Field names match Wallo's palette tokens,
/// plus [series2] for a chart's second series.
@immutable
class AppPalette {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.raised,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentText,
    required this.ink,
    required this.over,
    required this.overText,
    required this.nav,
    required this.series2,
  });

  final Color bg; // screen background
  final Color surface; // cards
  final Color raised; // chips, icon tiles, empty bar tracks
  final Color line; // borders and dividers
  final Color text;
  final Color muted; // secondary text
  final Color accent; // hero card, primary buttons, chart bars
  final Color accentText; // accent used as text (links, active tab)
  final Color ink; // text on top of accent
  final Color over; // errors, delete
  final Color overText;
  final Color nav; // bottom nav background
  final Color series2; // a chart's second series

  bool get isLight =>
      ThemeData.estimateBrightnessForColor(bg) == Brightness.light;

  /// The palette the app is drawing with right now. Set by the app root
  /// whenever the choice changes; read through AppColors.
  static AppPalette current = coral;

  static AppPalette of(PaletteKey key) => switch (key) {
    PaletteKey.coral => coral,
    PaletteKey.coralDay => coralDay,
    PaletteKey.ocean => ocean,
    PaletteKey.plum => plum,
    PaletteKey.sunset => sunset,
    PaletteKey.paper => paper,
    PaletteKey.mono => mono,
    PaletteKey.mint => mint,
  };

  static const coral = AppPalette(
    bg: Color(0xFF0E1014),
    surface: Color(0xFF181B21),
    raised: Color(0xFF20242B),
    line: Color(0xFF262A31),
    text: Color(0xFFF1F2F5),
    muted: Color(0xFF9AA1AD),
    accent: Color(0xFFFF8A65),
    accentText: Color(0xFFFF8A65),
    ink: Color(0xFF2A0E05),
    over: Color(0xFFFF6B6B),
    overText: Color(0xFFFF8C8C),
    nav: Color(0xFF181B21),
    series2: Color(0xFF9FB4FF),
  );

  static const coralDay = AppPalette(
    bg: Color(0xFFF6F6F7),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEFF0F2),
    line: Color(0xFFE7E8EB),
    text: Color(0xFF0E1014),
    muted: Color(0xFF5F6672),
    accent: Color(0xFFFF8A65),
    accentText: Color(0xFFB8421C),
    ink: Color(0xFF2A0E05),
    over: Color(0xFFC62828),
    overText: Color(0xFFB3261E),
    nav: Color(0xFFFFFFFF),
    series2: Color(0xFF3D6FF0),
  );

  static const ocean = AppPalette(
    bg: Color(0xFF08131F),
    surface: Color(0xFF0F2033),
    raised: Color(0xFF16304B),
    line: Color(0xFF1E3651),
    text: Color(0xFFEAF2FB),
    muted: Color(0xFF9DB2C8),
    accent: Color(0xFFC6F432),
    accentText: Color(0xFFC6F432),
    ink: Color(0xFF0A1724),
    over: Color(0xFFFF6B6B),
    overText: Color(0xFFFF8C8C),
    nav: Color(0xFF0A1726),
    series2: Color(0xFF7CC4FF),
  );

  static const plum = AppPalette(
    bg: Color(0xFF1A1220),
    surface: Color(0xFF241A2C),
    raised: Color(0xFF30233A),
    line: Color(0xFF3A2C46),
    text: Color(0xFFF6EEF4),
    muted: Color(0xFFBBA9BA),
    accent: Color(0xFFFFB38A),
    accentText: Color(0xFFFFB38A),
    ink: Color(0xFF2A1508),
    over: Color(0xFFFF6F91),
    overText: Color(0xFFFF8FA8),
    nav: Color(0xFF160F1B),
    series2: Color(0xFFC7A6FF),
  );

  static const sunset = AppPalette(
    bg: Color(0xFFFFF3EA),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFDE4D3),
    line: Color(0xFFF1D9C7),
    text: Color(0xFF2B1B12),
    muted: Color(0xFF6E5547),
    accent: Color(0xFFFF5A36),
    accentText: Color(0xFFB7330F),
    ink: Color(0xFF2B1B12),
    over: Color(0xFFC81E4A),
    overText: Color(0xFFA3183C),
    nav: Color(0xFFFFFFFF),
    series2: Color(0xFF2E6BE6),
  );

  static const paper = AppPalette(
    bg: Color(0xFFF4F1EA),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFECE7DC),
    line: Color(0xFFE2DCCF),
    text: Color(0xFF1C1B19),
    muted: Color(0xFF5F5A51),
    accent: Color(0xFF2F5D50),
    accentText: Color(0xFF2F5D50),
    ink: Color(0xFFFFFFFF),
    over: Color(0xFFD2461E),
    overText: Color(0xFFA93613),
    nav: Color(0xFFFFFFFF),
    series2: Color(0xFFC08A2E),
  );

  static const mono = AppPalette(
    bg: Color(0xFFF4F4F4),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEAEAEA),
    line: Color(0xFFDCDCDC),
    text: Color(0xFF111111),
    muted: Color(0xFF555555),
    accent: Color(0xFF111111),
    accentText: Color(0xFF111111),
    ink: Color(0xFFFFFFFF),
    over: Color(0xFFC62828),
    overText: Color(0xFFB3261E),
    nav: Color(0xFFFFFFFF),
    series2: Color(0xFF8A8A8A),
  );

  static const mint = AppPalette(
    bg: Color(0xFF0B100E),
    surface: Color(0xFF141B18),
    raised: Color(0xFF1C2622),
    line: Color(0xFF24302C),
    text: Color(0xFFEDF3F0),
    muted: Color(0xFF9AA8A2),
    accent: Color(0xFF3DDC97),
    accentText: Color(0xFF3DDC97),
    ink: Color(0xFF06120C),
    over: Color(0xFFFF6B5B),
    overText: Color(0xFFFF8A7D),
    nav: Color(0xFF0F1513),
    series2: Color(0xFF8DB8FF),
  );
}

/// The chosen palette, kept on the phone across restarts.
class PaletteNotifier extends Notifier<PaletteKey> {
  @override
  PaletteKey build() {
    final saved = ref.watch(prefsProvider).getString('palette');
    return PaletteKey.values.firstWhere(
      (k) => k.name == saved,
      orElse: () => PaletteKey.coral,
    );
  }

  void select(PaletteKey key) {
    state = key;
    ref.read(prefsProvider).setString('palette', key.name);
  }
}

final paletteProvider = NotifierProvider<PaletteNotifier, PaletteKey>(
  PaletteNotifier.new,
);

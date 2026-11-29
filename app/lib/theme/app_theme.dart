import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'palettes.dart';

/// Fonts shared with Wallo: Manrope for text, Bricolage Grotesque for
/// headings and big numbers. Both are bundled (assets/google_fonts).
abstract final class AppText {
  /// Widget tests set this to false, so text uses the default font there.
  static bool useGoogleFonts = true;

  static TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) {
    final style = TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.ink,
      letterSpacing: size >= 40 ? -size * 0.04 : -0.5,
      height: size >= 40 ? 0.95 : 1.15,
    );
    return useGoogleFonts
        ? GoogleFonts.bricolageGrotesque(textStyle: style)
        : style.copyWith(fontFamily: offlineDisplayFamily);
  }

  /// Heading font when Google Fonts is off (screenshots load one under
  /// this name; plain tests leave it null).
  static String? offlineDisplayFamily;

  static TextStyle mono(double size, {Color? color, double height = 1.5}) {
    final style = TextStyle(
      fontSize: size,
      height: height,
      color: color ?? AppColors.ink,
    );
    return useGoogleFonts
        ? GoogleFonts.jetBrainsMono(textStyle: style)
        : style.copyWith(fontFamily: 'monospace');
  }
}

/// Headings (kept as a short name; most screens use it).
TextStyle display(double size, {Color? color}) =>
    AppText.display(size, color: color);

ThemeData buildTheme(AppPalette p) {
  final brightness = ThemeData.estimateBrightnessForColor(p.bg);
  final base = ThemeData(useMaterial3: true, brightness: brightness);
  final text =
      (AppText.useGoogleFonts
              ? GoogleFonts.manropeTextTheme(base.textTheme)
              : base.textTheme)
          .apply(bodyColor: p.text, displayColor: p.text);
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: p.line),
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    textTheme: text,
    dividerColor: p.line,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: p.accent,
          brightness: brightness,
        ).copyWith(
          primary: p.accent,
          onPrimary: p.ink,
          secondary: p.series2,
          surface: p.surface,
          onSurface: p.text,
          error: p.over,
          outline: p.line,
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: TextStyle(color: p.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: p.accent, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.text,
      contentTextStyle: TextStyle(color: p.bg),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
  );
}

/// Rebuilds every widget below [context]. Used after a palette change,
/// since screens read colors through AppColors rather than the theme.
void rebuildAll(BuildContext context) {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  (context as Element).visitChildren(mark);
}

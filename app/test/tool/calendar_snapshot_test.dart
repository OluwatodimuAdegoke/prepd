import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/main.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/theme/app_theme.dart';

/// Renders the Calendar tab's views into PNGs (for eyeballing).
void main() {
  final out = Platform.environment['SNAP_OUT'];
  testWidgets('calendar snapshots', (tester) async {
    if (out == null) return;
    GoogleFonts.config.allowRuntimeFetching = false;
    AppText.useGoogleFonts = false;
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const RepaintBoundary(child: ProviderScope(child: SlideToNotesApp())),
    );
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await c.read(authProvider.notifier).signInWithApple();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-Calendar')));
    await tester.pumpAndSettle();
    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    await shot('cal_agenda');
    await tester.tap(find.byKey(const ValueKey('agenda-handle')));
    await tester.pumpAndSettle();
    await shot('cal_agenda_week');
    await tester.tap(find.byKey(const ValueKey('cal-month')));
    await tester.pumpAndSettle();
    await shot('cal_month');
  });
}

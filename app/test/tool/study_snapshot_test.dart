import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/main.dart';
import 'package:prepd/providers/focus_timer.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/theme/app_theme.dart';

/// Renders the Study tab's timer into PNGs (for eyeballing).
void main() {
  final out = Platform.environment['SNAP_OUT'];
  testWidgets('study snapshots', (tester) async {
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
    await tester.tap(find.byKey(const ValueKey('nav-Study')));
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

    await shot('study_ready');
    await tester.tap(find.byKey(const ValueKey('focus-start')));
    await tester.pump(const Duration(minutes: 19, seconds: 3));
    await shot('study_running');
    tester.view.physicalSize = const Size(844 * 2, 390 * 2);
    await tester.pump(const Duration(seconds: 1));
    await shot('study_landscape');
    c.read(focusTimerProvider.notifier).stop();
    await tester.pumpAndSettle();
  });
}

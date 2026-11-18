import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/theme/app_colors.dart';
import 'package:prepd/widgets/main_shell.dart';

/// Renders the nav bar for each selected tab into PNGs (for eyeballing).
void main() {
  final out = Platform.environment['NAV_OUT'];
  testWidgets('nav snapshots', (tester) async {
    if (out == null) return;
    tester.view.physicalSize = const Size(390 * 2, 140 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    for (final i in [0, 2, 4]) {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: AppColors.ground,
            body: Align(
              alignment: Alignment.bottomCenter,
              child: RepaintBoundary(
                key: key,
                child: Container(
                  color: AppColors.ground,
                  child: BubbleNavBar(currentIndex: i, onTap: (_) {}),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/nav_$i.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  });
}

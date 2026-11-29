import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prepd/main.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/router.dart';
import 'package:prepd/services/syllabus_reader.dart';
import 'package:prepd/theme/app_theme.dart';

/// Renders a list of routes into PNGs (for eyeballing). SNAP_OUT=dir,
/// SNAP_ROUTES=comma list (default: the older screens), SNAP_SCALE=2 for
/// sharp images (the README's screenshots).
/// Real fonts, so the PNGs show words instead of test blocks.
Future<void> _loadFonts() async {
  final text = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final f = File('assets/google_fonts/Manrope-$w.ttf');
    text.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await text.load();
  final heads = FontLoader('Bricolage');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final f = File('assets/google_fonts/BricolageGrotesque-$w.ttf');
    heads.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await heads.load();
  AppText.offlineDisplayFamily = 'Bricolage';
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final mono = FontLoader('monospace');
  for (final w in ['Regular', 'Medium', 'Bold']) {
    final f = File(
      '$root/bin/cache/dart-sdk/bin/resources/devtools/assets/fonts/'
      'Roboto_Mono/RobotoMono-$w.ttf',
    );
    if (f.existsSync()) {
      mono.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
  }
  await mono.load();
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

void main() {
  final out = Platform.environment['SNAP_OUT'];
  final routes =
      (Platform.environment['SNAP_ROUTES'] ??
              '/welcome,/sign-in,/library,/topic/t-os,/note/n-cpu,/snap/t-os,'
                  '/generating/t-os,/failed/t-os,/keep/n-cpu,/flashcards,/search,'
                  '/topic/new')
          .split(',');
  testWidgets('screen snapshots', (tester) async {
    if (out == null) return;
    await tester.runAsync(_loadFonts);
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
    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        final image = await boundary.toImage(
          pixelRatio:
              double.tryParse(Platform.environment['SNAP_SCALE'] ?? '') ?? 1,
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    for (final r in routes) {
      final auth = r == '/welcome' || r == '/sign-in';
      if (auth && c.read(authProvider)) {
        await c.read(authProvider.notifier).signOut();
      } else if (!auth && !c.read(authProvider)) {
        await c.read(authProvider.notifier).signInWithApple();
      }
      await tester.pumpAndSettle();
      // The review as a real read would show it (no "sample" banner).
      final s = sampleSyllabus();
      c
          .read(routerProvider)
          .go(
            r,
            extra: r == '/course/review'
                ? SyllabusResult(
                    code: s.code,
                    name: s.name,
                    instructor: s.instructor,
                    section: s.section,
                    meetings: s.meetings,
                    weights: s.weights,
                    items: s.items,
                  )
                : null,
          );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      final name = r.replaceAll('/', '_').replaceFirst('_', '');
      await shot(name.isEmpty ? 'today' : name);
    }
    c.read(routerProvider).go('/');
    await tester
        .pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        )
        .catchError((_) => 0);
  });
}

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/library_provider.dart';
import 'firebase_options.dart';
import 'router.dart';
import 'services/prefs.dart';
import 'services/reminders.dart';
import 'services/slide_files.dart';
import 'services/upload_queue.dart';
import 'theme/app_theme.dart';
import 'theme/palettes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Phones keep an offline copy by default; the web needs asking.
  if (kIsWeb) {
    fs.FirebaseFirestore.instance.settings = const fs.Settings(
      persistenceEnabled: true,
    );
  }
  // Saved slide images live on the phone; find their folder before the
  // first screen draws so thumbnails show straight away.
  final files = DeviceSlideFiles();
  if (!kIsWeb) await files.init();
  // Settings, palette and viewed term, so the first frame already uses them.
  final prefs = await Prefs.load();
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        if (!kIsWeb) slideFilesProvider.overrideWithValue(files),
      ],
      child: const SlideToNotesApp(),
    ),
  );
}

class SlideToNotesApp extends ConsumerWidget {
  const SlideToNotesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final largerText = ref.watch(settingsProvider.select((s) => s.largerText));
    // Keeps uploading slides in the background while the app is open.
    ref.watch(uploadQueueProvider);
    // Keeps phone reminders in step with deadlines and focus sessions.
    ref.watch(reminderSyncProvider);
    final palette = AppPalette.of(ref.watch(paletteProvider));
    AppPalette.current = palette;

    // Screens read colors through AppColors, so redraw all of them when
    // the palette changes.
    ref.listen(paletteProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) rebuildAll(context);
      });
    });

    return MaterialApp.router(
      title: 'Prepd',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(palette),
      routerConfig: router,
      builder: (context, child) {
        if (!largerText) return child!;
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(media.textScaler.scale(1) * 1.15),
          ),
          child: child!,
        );
      },
    );
  }
}

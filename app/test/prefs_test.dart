import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/providers/library_provider.dart';
import 'package:prepd/providers/planner_provider.dart';
import 'package:prepd/services/prefs.dart';
import 'package:prepd/theme/palettes.dart';

void main() {
  test('settings, palette and viewed term survive a restart', () {
    final prefs = Prefs.memory();
    ProviderContainer open() =>
        ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);

    final first = open();
    first
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(flipToFocus: false, remindersOn: false));
    first.read(paletteProvider.notifier).select(PaletteKey.ocean);
    first.read(plannerProvider.notifier).selectTerm('term-x');
    first.dispose();

    final again = open();
    expect(again.read(settingsProvider).flipToFocus, isFalse);
    expect(again.read(settingsProvider).remindersOn, isFalse);
    expect(again.read(paletteProvider), PaletteKey.ocean);
    expect(again.read(plannerProvider).currentTermId, 'term-x');
    again.dispose();
  });
}

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Face down (true) or not (false), from the accelerometer. Gravity reads
/// about -9.8 on the z axis when the screen faces the table.
///
/// It waits a moment before deciding (a second face down, half a second
/// lifted), so putting the phone down or a nudge doesn't flicker.
Stream<bool> faceDownFrom(
  Stream<double> z, {
  Duration settleDown = const Duration(milliseconds: 1000),
  Duration settleUp = const Duration(milliseconds: 500),
}) {
  late StreamController<bool> out;
  StreamSubscription<double>? sub;
  bool? current;
  DateTime? downSince, upSince;

  void onZ(double v) {
    final now = clock.now();
    if (v < -8.0) {
      upSince = null;
      downSince ??= now;
      if (current != true && now.difference(downSince!) >= settleDown) {
        current = true;
        out.add(true);
      }
    } else if (v > -6.0) {
      downSince = null;
      upSince ??= now;
      if (current != false && now.difference(upSince!) >= settleUp) {
        current = false;
        out.add(false);
      }
    }
  }

  out = StreamController<bool>(
    onListen: () => sub = z.listen(onZ),
    onCancel: () => sub?.cancel(),
  );
  return out.stream;
}

/// The phone's face-down stream. No sensors in tests or on the web, so
/// it's empty there (tests override this to simulate flips).
final faceDownProvider = Provider<Stream<bool>>((ref) {
  if (kIsWeb || Firebase.apps.isEmpty) return const Stream.empty();
  return faceDownFrom(
    accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).map((e) => e.z),
  );
});

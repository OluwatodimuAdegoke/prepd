import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../services/flip_detector.dart';
import '../services/reminders.dart';
import 'library_provider.dart';
import 'planner_provider.dart';

/// The focus timer. Lives above the screens, so it keeps counting when you
/// switch tabs. It runs off the clock (when it will end), not a count of
/// ticks, so it stays right if the screen sleeps. Finishing (or stopping
/// early) logs the minutes spent and how often the phone was picked up.
/// What just ended, for the finish card.
class FinishedFocus {
  const FinishedFocus({
    required this.minutes,
    required this.label,
    required this.pickups,
    required this.wasBreak,
    required this.lastFocus,
  });

  final int minutes;
  final String label;
  final int pickups;
  final bool wasBreak;

  /// The focus length to offer again ("Another 50 min").
  final Duration lastFocus;
}

class FocusTimerState {
  const FocusTimerState({
    this.topicId,
    this.deadlineId,
    this.label = 'Study',
    this.total = const Duration(minutes: 50),
    this.remaining = const Duration(minutes: 50),
    this.running = false,
    this.startedAt,
    this.pickups = 0,
    this.faceDown = false,
    this.isBreak = false,
    this.finished,
  });

  final String? topicId;
  final String? deadlineId;
  final String label;
  final Duration total;
  final Duration remaining;
  final bool running;

  /// When the current session first started; null before the first Start.
  final DateTime? startedAt;

  /// Times the phone was lifted while focusing.
  final int pickups;

  /// The phone is lying face down right now.
  final bool faceDown;

  /// A break is running instead of focus (not logged, no pick-ups).
  final bool isBreak;

  /// Set when a session or break runs out; cleared by the finish card.
  final FinishedFocus? finished;

  bool get started => startedAt != null;
  double get progress =>
      total.inSeconds == 0 ? 0 : 1 - remaining.inSeconds / total.inSeconds;

  FocusTimerState copyWith({
    String? topicId,
    String? deadlineId,
    bool clearDeadline = false,
    String? label,
    Duration? total,
    Duration? remaining,
    bool? running,
    DateTime? startedAt,
    bool clearStart = false,
    int? pickups,
    bool? faceDown,
    bool? isBreak,
    FinishedFocus? finished,
    bool clearFinished = false,
  }) => FocusTimerState(
    topicId: topicId ?? this.topicId,
    deadlineId: clearDeadline ? null : (deadlineId ?? this.deadlineId),
    label: label ?? this.label,
    total: total ?? this.total,
    remaining: remaining ?? this.remaining,
    running: running ?? this.running,
    startedAt: clearStart ? null : (startedAt ?? this.startedAt),
    pickups: pickups ?? this.pickups,
    faceDown: faceDown ?? this.faceDown,
    isBreak: isBreak ?? this.isBreak,
    finished: clearFinished ? null : (finished ?? this.finished),
  );
}

class FocusTimer extends Notifier<FocusTimerState> {
  Timer? _ticker;
  DateTime? _endsAt;
  StreamSubscription<bool>? _flips;
  bool _studyVisible = false;

  /// The last focus length, to offer it again after a break.
  Duration _focusLength = const Duration(minutes: 50);

  @override
  FocusTimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _flips?.cancel();
    });
    ref.listen(settingsProvider.select((s) => s.flipToFocus), (_, _) => _arm());
    return const FocusTimerState();
  }

  void choose({String? topicId, String? deadlineId, String? label}) {
    if (state.started) return;
    state = state.copyWith(
      topicId: topicId,
      deadlineId: deadlineId,
      clearDeadline: deadlineId == null,
      label: label,
    );
  }

  void setLength(Duration d) {
    if (state.started) return;
    state = state.copyWith(total: d, remaining: d);
  }

  void start() {
    if (state.running) return;
    if (!state.isBreak) _focusLength = state.total;
    _endsAt = clock.now().add(state.remaining);
    state = state.copyWith(
      running: true,
      startedAt: state.startedAt ?? clock.now(),
      clearFinished: true,
    );
    _scheduleAlarm();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _awake(true);
    _arm();
  }

  void pause() {
    if (!state.running) return;
    _ticker?.cancel();
    final left = _left();
    _endsAt = null;
    state = state.copyWith(running: false, remaining: left);
    _awake(false);
    _cancelAlarm();
  }

  /// Ends the session now and logs the minutes spent so far.
  void stop() => _finish(ranOut: false);

  /// A break of [length]; its end alarms too.
  void startBreak(Duration length) {
    if (state.running) return;
    state = state.copyWith(
      isBreak: true,
      total: length,
      remaining: length,
      clearStart: true,
      clearFinished: true,
      pickups: 0,
    );
    start();
  }

  /// Back to focus with the last length, and start it.
  void anotherRound() {
    if (state.running) return;
    state = state.copyWith(
      isBreak: false,
      total: _focusLength,
      remaining: _focusLength,
      clearStart: true,
      clearFinished: true,
      pickups: 0,
    );
    start();
  }

  /// Closes the finish card and sets the timer back to a focus session.
  void dismissFinished() {
    state = state.copyWith(
      clearFinished: true,
      isBreak: false,
      total: _focusLength,
      remaining: _focusLength,
    );
  }

  String get _alarmTitle =>
      state.isBreak ? 'Break’s over' : 'Focus done: ${state.label}';

  String get _alarmBody => state.isBreak
      ? 'Ready for the next round?'
      : '${state.total.inMinutes} min · take a break or keep going';

  void _scheduleAlarm() {
    final end = _endsAt;
    if (end == null) return;
    unawaited(
      ref
          .read(remindersProvider)
          .alarmAt(focusEndAlarm, end, _alarmTitle, _alarmBody, route: '/study')
          .catchError((_) {}),
    );
  }

  void _cancelAlarm() => unawaited(
    ref.read(remindersProvider).cancel(focusEndAlarm).catchError((_) {}),
  );

  Duration _left() {
    final end = _endsAt;
    if (end == null) return state.remaining;
    final left = end.difference(clock.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _tick() {
    final left = _left();
    if (left <= Duration.zero) {
      state = state.copyWith(remaining: Duration.zero);
      _finish(ranOut: true);
    } else {
      // Rounded up to whole seconds, so the digits change once a second.
      final secs = (left.inMilliseconds + 999) ~/ 1000;
      state = state.copyWith(remaining: Duration(seconds: secs));
    }
  }

  void _finish({required bool ranOut}) {
    _ticker?.cancel();
    final left = _left();
    _endsAt = null;
    final spent = state.total - left;
    final started = state.startedAt;
    final wasBreak = state.isBreak;
    if (ranOut) {
      // The app is open: show it now rather than wait for the scheduled
      // alarm (which can run a few minutes late while the phone dozes).
      final reminders = ref.read(remindersProvider);
      final title = _alarmTitle, body = _alarmBody;
      unawaited(
        reminders
            .cancel(focusEndAlarm)
            .then((_) => reminders.showNow(title, body, route: '/study'))
            .catchError((_) {}),
      );
      unawaited(HapticFeedback.vibrate());
    } else {
      _cancelAlarm();
    }
    final summary = FinishedFocus(
      minutes: (spent.inSeconds / 60).round(),
      label: state.label,
      pickups: state.pickups,
      wasBreak: wasBreak,
      lastFocus: _focusLength,
    );
    if (started != null && !wasBreak) {
      ref
          .read(plannerProvider.notifier)
          .logFocus(
            start: started,
            minutes: (spent.inSeconds / 60).round(),
            topicId: state.topicId,
            deadlineId: state.deadlineId,
            label: state.label,
            pickups: state.pickups,
          );
    }
    state = state.copyWith(
      running: false,
      isBreak: false,
      total: _focusLength,
      remaining: _focusLength,
      clearStart: true,
      pickups: 0,
      finished: ranOut ? summary : null,
      clearFinished: !ranOut,
    );
    _awake(false);
    _arm();
  }

  // ---- Flip to focus ---------------------------------------------------

  /// The Study tab is on screen (the shell tells us). Flips only count
  /// there, or while a session is under way, so putting the phone down on
  /// another tab doesn't start anything.
  void setStudyVisible(bool visible) {
    if (_studyVisible == visible) return;
    _studyVisible = visible;
    _arm();
  }

  void _arm() {
    final on = ref.read(settingsProvider).flipToFocus;
    final want = on && (_studyVisible || state.started);
    if (want && _flips == null) {
      _flips = ref.read(faceDownProvider).listen(_onFlip);
    } else if (!want && _flips != null) {
      _flips!.cancel();
      _flips = null;
    }
  }

  void _onFlip(bool down) {
    final was = state.faceDown;
    state = state.copyWith(faceDown: down);
    if (state.isBreak || state.finished != null) return;
    if (down && !state.running) {
      start();
      unawaited(HapticFeedback.mediumImpact());
    } else if (!down && was && state.running) {
      pause();
      state = state.copyWith(pickups: state.pickups + 1);
      unawaited(HapticFeedback.heavyImpact());
    }
  }

  void _awake(bool on) {
    // Keeps the screen from locking (which would stop the sensors).
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }
}

final focusTimerProvider = NotifierProvider<FocusTimer, FocusTimerState>(
  FocusTimer.new,
);

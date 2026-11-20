import 'dart:async';
import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/planner.dart';
import '../providers/library_provider.dart';
import '../providers/planner_provider.dart';
import '../router.dart';
import '../widgets/prepd_ui.dart';

/// One notification to show at [at].
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.route,
  });

  /// Stable for the same deadline and reminder, so re-syncing replaces it.
  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// Where tapping it goes.
  final String route;
}

/// "tomorrow", "in 3 days", "in 2 hours", "in 30 minutes".
String inLabel(Duration d) {
  if (d.inMinutes >= 60 * 24) {
    final days = (d.inMinutes / (60 * 24)).round();
    return days == 1 ? 'tomorrow' : 'in $days days';
  }
  if (d.inMinutes >= 60) {
    final h = (d.inMinutes / 60).round();
    return h == 1 ? 'in 1 hour' : 'in $h hours';
  }
  return 'in ${d.inMinutes} minutes';
}

int _stableId(String key) {
  // FNV-1a, so ids are the same on every run (String.hashCode isn't).
  var h = 0x811c9dc5;
  for (final c in key.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0x7fffffff;
  }
  return h;
}

/// Every reminder still ahead: each deadline's reminders (before it's due)
/// and a nudge when a planned focus session starts. Soonest first, at
/// most [limit] (phones cap scheduled alarms).
List<PlannedReminder> planReminders(
  PlannerState plan,
  String? Function(String topicId) codeOf,
  DateTime now, {
  int limit = 60,
}) {
  final out = <PlannedReminder>[];
  for (final d in plan.deadlines) {
    final due = d.due;
    final code = codeOf(d.topicId);
    if (d.done || due == null || code == null || !due.isAfter(now)) continue;
    for (final r in d.reminders) {
      final at = due.subtract(r);
      if (!at.isAfter(now)) continue;
      final when = inLabel(r);
      out.add(
        PlannedReminder(
          id: _stableId('${d.id}/${r.inMinutes}'),
          at: at,
          title: d.type == ItemType.exam
              ? '$code ${d.title} $when'
              : '${d.title} due $when',
          body: [
            code,
            '${dayLabel(due)} · ${hm(due)}',
            if (d.room.isNotEmpty) d.room,
            if (d.weight != null) '${percentLabel(d.weight!)}%',
          ].join(' · '),
          route: '/deadline/${d.id}',
        ),
      );
    }
  }
  for (final f in plan.focus) {
    if (f.done || !f.start.isAfter(now)) continue;
    final code = f.topicId == null ? null : codeOf(f.topicId!);
    out.add(
      PlannedReminder(
        id: _stableId('focus/${f.id}'),
        at: f.start,
        title: 'Time to focus: ${f.label.isEmpty ? 'study' : f.label}',
        body: ['${f.minutes} min', ?code].join(' · '),
        route: '/study',
      ),
    );
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.take(limit).toList();
}

/// Shows and schedules notifications on the phone.
abstract class Reminders {
  Future<void> init(void Function(String route) onTap);
  Future<bool> askPermission();
  Future<void> replaceAll(List<PlannedReminder> reminders);
  Future<void> cancelAll();
  Future<void> showNow(String title, String body, {String? route, int id = 1});

  /// A one-off alarm (focus or break ending), kept apart from the deadline
  /// reminders so their resync never removes it.
  Future<void> alarmAt(
    int id,
    DateTime at,
    String title,
    String body, {
    String? route,
  });
  Future<void> cancel(int id);
}

/// Ids of the timer's own alarms.
const focusEndAlarm = 900001;

class DeviceReminders implements Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Future<void>? _starting;
  void Function(String route) _onTap = (_) {};

  /// The timer's alarms: loud, on their own channel.
  static const _alarm = NotificationDetails(
    android: AndroidNotificationDetails(
      'timer',
      'Focus timer',
      channelDescription: 'When a focus session or break ends',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      color: Color(0xFFFF8A65),
    ),
    iOS: DarwinNotificationDetails(presentSound: true),
  );

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Deadlines, exams and planned focus sessions',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFFFF8A65),
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<void> init(void Function(String route) onTap) async {
    _onTap = onTap;
    if (_ready) return;
    await (_starting ??= _start());
  }

  Future<void> _start() async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) _onTap(r.payload!);
      },
    );
    _ready = true;
    // Opened by tapping a notification while the app was closed.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final route = launch?.notificationResponse?.payload;
    if ((launch?.didNotificationLaunchApp ?? false) && route != null) {
      _onTap(route);
    }
  }

  @override
  Future<bool> askPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    await init(_onTap);
    // Clear the old reminders, but leave the timer's alarm alone.
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id != focusEndAlarm) await _plugin.cancel(id: p.id);
    }
    for (final r in reminders) {
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: _details,
        // Inexact: no special alarm permission needed; may be a few
        // minutes late when the phone is dozing.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.route,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await init(_onTap);
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id != focusEndAlarm) await _plugin.cancel(id: p.id);
    }
  }

  @override
  Future<void> alarmAt(
    int id,
    DateTime at,
    String title,
    String body, {
    String? route,
  }) async {
    await init(_onTap);
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: _alarm,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: route,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await init(_onTap);
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> showNow(
    String title,
    String body, {
    String? route,
    int id = 1,
  }) async {
    await init(_onTap);
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: route == '/study' ? _alarm : _details,
      payload: route,
    );
  }
}

/// Tests and previews: records what would be scheduled.
class FakeReminders implements Reminders {
  List<PlannedReminder> scheduled = [];
  final shown = <String>[];

  @override
  Future<void> init(void Function(String route) onTap) async {}
  @override
  Future<bool> askPermission() async => true;
  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async =>
      scheduled = reminders;
  @override
  Future<void> cancelAll() async => scheduled = [];
  @override
  Future<void> showNow(
    String title,
    String body, {
    String? route,
    int id = 1,
  }) async {
    shown.add(title);
    lastRoute = route;
  }

  /// Where the last shown notification would open.
  String? lastRoute;

  /// The timer alarm waiting to go off, if any.
  ({int id, DateTime at, String title})? alarm;

  @override
  Future<void> alarmAt(
    int id,
    DateTime at,
    String title,
    String body, {
    String? route,
  }) async => alarm = (id: id, at: at, title: title);

  @override
  Future<void> cancel(int id) async {
    if (alarm?.id == id) alarm = null;
  }
}

final remindersProvider = Provider<Reminders>(
  (ref) =>
      Firebase.apps.isEmpty || kIsWeb ? FakeReminders() : DeviceReminders(),
);

/// Keeps the phone's scheduled reminders in step with the planner: after
/// any change (a second's pause, so a burst of edits schedules once) every
/// reminder is replaced. Watched by the app root.
final reminderSyncProvider = Provider<void>((ref) {
  final reminders = ref.watch(remindersProvider);
  final on = ref.watch(settingsProvider.select((s) => s.remindersOn));
  Timer? pending;
  var started = false;

  Future<void> sync() async {
    if (!on) {
      await reminders.cancelAll();
      return;
    }
    final lib = ref.read(libraryProvider);
    await reminders.replaceAll(
      planReminders(
        ref.read(plannerProvider),
        (id) => lib.topic(id)?.code,
        DateTime.now(),
      ),
    );
  }

  void schedule() {
    pending?.cancel();
    pending = Timer(const Duration(seconds: 1), () async {
      if (!started) {
        started = true;
        await reminders.init((route) => ref.read(routerProvider).push(route));
        if (on) await reminders.askPermission();
      }
      await sync();
    });
  }

  ref.listen(plannerProvider, (_, _) => schedule());
  ref.listen(libraryProvider.select((l) => l.topics), (_, _) => schedule());
  ref.onDispose(() => pending?.cancel());
  schedule();
});

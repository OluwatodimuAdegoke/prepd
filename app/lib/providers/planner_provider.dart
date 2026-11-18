import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/planner_repository.dart';
import '../models/planner.dart';
import '../services/prefs.dart';
import 'library_provider.dart';

/// Terms, course details, deadlines and focus sessions, kept in step with
/// the repository (Firestore when signed in, sample data in previews).
class PlannerState {
  const PlannerState({
    required this.terms,
    required this.courses,
    required this.deadlines,
    required this.focus,
    required this.currentTermId,
  });

  final List<Term> terms;
  final List<CourseInfo> courses;
  final List<Deadline> deadlines;
  final List<FocusSession> focus;
  final String? currentTermId;

  /// The chosen term; else the one running today; else the latest.
  Term? get term {
    for (final t in terms) {
      if (t.id == currentTermId) return t;
    }
    final now = DateTime.now();
    for (final t in terms) {
      if (!t.archived && t.contains(now)) return t;
    }
    if (terms.isEmpty) return null;
    return ([...terms]..sort((a, b) => b.start.compareTo(a.start))).first;
  }

  CourseInfo? course(String topicId) {
    for (final c in courses) {
      if (c.topicId == topicId) return c;
    }
    return null;
  }

  Deadline? deadline(String id) {
    for (final d in deadlines) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Class meetings on [day], skipping breaks and days outside the term.
  List<(String topicId, Meeting meeting)> classesOn(DateTime day) {
    final t = term;
    if (t == null || !t.contains(day) || t.isBreak(day)) return const [];
    final out = [
      for (final c in courses)
        if (c.termId == t.id)
          for (final m in c.meetings)
            if (m.weekday == day.weekday) (c.topicId, m),
    ]..sort((a, b) => a.$2.start.compareTo(b.$2.start));
    return out;
  }

  /// The course whose class is on at [now] (from 10 minutes before it
  /// starts to 10 minutes after it ends): where Snap puts slides.
  String? classAt(DateTime now) {
    for (final (topicId, m) in classesOn(now)) {
      final from = m.startOn(now).subtract(const Duration(minutes: 10));
      final to = m.endOn(now).add(const Duration(minutes: 10));
      if (!now.isBefore(from) && now.isBefore(to)) return topicId;
    }
    return null;
  }

  /// The next class from [now] on, up to a week ahead.
  (String topicId, Meeting meeting, DateTime start)? nextClass(DateTime now) {
    for (var i = 0; i < 8; i++) {
      final day = dateOnly(now).plusDays(i);
      for (final (topicId, m) in classesOn(day)) {
        final end = m.endOn(day);
        if (end.isAfter(now)) return (topicId, m, m.startOn(day));
      }
    }
    return null;
  }

  List<Deadline> deadlinesFor(String topicId) =>
      deadlines.where((d) => d.topicId == topicId).toList()..sort(_byDue);

  /// Not done, due from [from] up to [days] days later (TBA ones excluded).
  List<Deadline> dueWithin(DateTime from, int days) {
    final until = dateOnly(from).plusDays(days + 1);
    return deadlines
        .where(
          (d) =>
              !d.done &&
              d.due != null &&
              !d.due!.isBefore(dateOnly(from)) &&
              d.due!.isBefore(until),
        )
        .toList()
      ..sort(_byDue);
  }

  List<Deadline> get overdue {
    final now = DateTime.now();
    return deadlines
        .where((d) => !d.done && d.due != null && d.due!.isBefore(now))
        .toList()
      ..sort(_byDue);
  }

  /// Exams still ahead, soonest first.
  List<Deadline> upcomingExams(DateTime now) =>
      deadlines
          .where(
            (d) =>
                d.type == ItemType.exam &&
                !d.done &&
                d.due != null &&
                d.due!.isAfter(now),
          )
          .toList()
        ..sort(_byDue);

  /// Everything happening on [day], in time order: classes, planned focus
  /// sessions and deadlines due.
  List<PlanEntry> planFor(
    DateTime day,
    String Function(String topicId) codeOf,
  ) {
    final out = <PlanEntry>[
      for (final (topicId, m) in classesOn(day))
        PlanEntry(
          type: ItemType.classSession,
          time: m.startOn(day),
          end: m.endOn(day),
          title: codeOf(topicId),
          subtitle: 'Class${m.room.isEmpty ? '' : ' · ${m.room}'}',
          topicId: topicId,
          room: m.room,
        ),
      for (final f in focus)
        if (dateOnly(f.start) == dateOnly(day))
          PlanEntry(
            type: ItemType.focus,
            time: f.start,
            end: f.start.add(Duration(minutes: f.minutes)),
            title: f.label.isEmpty ? 'Focus' : f.label,
            subtitle: [
              'Focus',
              if (f.topicId != null) codeOf(f.topicId!),
              '${f.minutes} min',
            ].join(' · '),
            topicId: f.topicId,
          ),
      for (final d in deadlines)
        if (d.due != null && dateOnly(d.due!) == dateOnly(day))
          PlanEntry(
            type: d.type,
            time: d.due!,
            end: d.endsAt,
            title: d.title,
            subtitle: [
              d.type == ItemType.exam ? 'Exam' : 'Due',
              codeOf(d.topicId),
              if (d.weight != null) '${_pct(d.weight!)}%',
            ].join(' · '),
            topicId: d.topicId,
            deadlineId: d.id,
            room: d.room,
          ),
    ]..sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// Minutes of finished focus per day of the week containing [day],
  /// Monday first.
  List<int> focusWeek(DateTime day) {
    final monday = dateOnly(day).plusDays(-(day.weekday - 1));
    return [
      for (var i = 0; i < 7; i++)
        focus
            .where((f) => f.done && dateOnly(f.start) == monday.plusDays(i))
            .fold(0, (total, f) => total + f.minutes),
    ];
  }

  /// Pick-ups during finished focus sessions this week.
  int pickupsThisWeek(DateTime day) {
    final monday = dateOnly(day).plusDays(-(day.weekday - 1));
    final next = monday.plusDays(7);
    return focus
        .where(
          (f) => f.done && !f.start.isBefore(monday) && f.start.isBefore(next),
        )
        .fold(0, (n, f) => n + f.pickups);
  }

  /// Finished focus minutes this week per course.
  Map<String, int> focusByCourse(DateTime day) {
    final monday = dateOnly(day).plusDays(-(day.weekday - 1));
    final out = <String, int>{};
    for (final f in focus) {
      if (!f.done || f.topicId == null) continue;
      if (f.start.isBefore(monday) || !f.start.isBefore(monday.plusDays(7))) {
        continue;
      }
      out[f.topicId!] = (out[f.topicId!] ?? 0) + f.minutes;
    }
    return out;
  }

  PlannerState copyWith({
    List<Term>? terms,
    List<CourseInfo>? courses,
    List<Deadline>? deadlines,
    List<FocusSession>? focus,
    String? currentTermId,
  }) => PlannerState(
    terms: terms ?? this.terms,
    courses: courses ?? this.courses,
    deadlines: deadlines ?? this.deadlines,
    focus: focus ?? this.focus,
    currentTermId: currentTermId ?? this.currentTermId,
  );
}

int _byDue(Deadline a, Deadline b) {
  if (a.due == null && b.due == null) return 0;
  if (a.due == null) return 1;
  if (b.due == null) return -1;
  return a.due!.compareTo(b.due!);
}

String _pct(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// "25" or "2.5": a weight without a pointless ".0".
String percentLabel(double v) => _pct(v);

class PlannerNotifier extends Notifier<PlannerState> {
  static const _uuid = Uuid();
  late PlannerRepository _repo;

  @override
  PlannerState build() {
    _repo = ref.watch(plannerRepositoryProvider);
    final subs = [
      _repo.terms().listen((t) => state = state.copyWith(terms: t)),
      _repo.courses().listen((c) => state = state.copyWith(courses: c)),
      _repo.deadlines().listen((d) => state = state.copyWith(deadlines: d)),
      _repo.focus().listen((f) => state = state.copyWith(focus: f)),
    ];
    ref.onDispose(() {
      for (final s in subs) {
        s.cancel();
      }
    });
    return PlannerState(
      terms: const [],
      courses: const [],
      deadlines: const [],
      focus: const [],
      currentTermId: ref.read(prefsProvider).getString('viewedTerm'),
    );
  }

  void _view(String? id) => ref.read(prefsProvider).setString('viewedTerm', id);

  String _id(String prefix) => '$prefix-${_uuid.v4().substring(0, 8)}';

  void setTerm(Term term) {
    final exists = state.terms.any((t) => t.id == term.id);
    state = state.copyWith(
      terms: exists
          ? [for (final t in state.terms) t.id == term.id ? term : t]
          : [...state.terms, term],
      currentTermId: term.id,
    );
    _view(term.id);
    unawaited(_repo.saveTerm(term));
  }

  /// Shows [id]'s courses and classes (doesn't change the term itself).
  void selectTerm(String id) {
    state = state.copyWith(currentTermId: id);
    _view(id);
  }

  Term newTerm({
    required String name,
    required DateTime start,
    required DateTime end,
  }) {
    final t = Term(id: _id('term'), name: name, start: start, end: end);
    setTerm(t);
    return t;
  }

  void setCourse(CourseInfo info) {
    final exists = state.courses.any((c) => c.topicId == info.topicId);
    state = state.copyWith(
      courses: exists
          ? [
              for (final c in state.courses)
                c.topicId == info.topicId ? info : c,
            ]
          : [...state.courses, info],
    );
    unawaited(_repo.saveCourse(info));
  }

  Deadline addDeadline({
    required String topicId,
    required ItemType type,
    required String title,
    DateTime? due,
    double? weight,
    String room = '',
    String notes = '',
  }) {
    final d = Deadline(
      id: _id('d'),
      topicId: topicId,
      type: type,
      title: title,
      due: due,
      weight: weight,
      room: room,
      notes: notes,
    );
    addDeadlines([d]);
    return d;
  }

  void addDeadlines(List<Deadline> items) {
    state = state.copyWith(deadlines: [...state.deadlines, ...items]);
    unawaited(_repo.saveDeadlines(items));
  }

  void updateDeadline(Deadline d) {
    state = state.copyWith(
      deadlines: [for (final x in state.deadlines) x.id == d.id ? d : x],
    );
    unawaited(_repo.saveDeadlines([d]));
  }

  void toggleDone(String id) {
    final d = state.deadline(id);
    if (d != null) updateDeadline(d.copyWith(done: !d.done));
  }

  void deleteDeadline(String id) {
    state = state.copyWith(
      deadlines: [
        for (final d in state.deadlines)
          if (d.id != id) d,
      ],
    );
    unawaited(_repo.deleteDeadline(id));
  }

  /// Records a finished focus session.
  void logFocus({
    required DateTime start,
    required int minutes,
    String? topicId,
    String? deadlineId,
    String label = '',
    int pickups = 0,
  }) {
    if (minutes <= 0) return;
    final f = FocusSession(
      id: _id('f'),
      start: start,
      minutes: minutes,
      topicId: topicId,
      deadlineId: deadlineId,
      label: label,
      done: true,
      pickups: pickups,
    );
    state = state.copyWith(focus: [...state.focus, f]);
    unawaited(_repo.saveFocus(f));
  }

  /// Puts a study session on the calendar for later.
  void planFocus({
    required DateTime start,
    required int minutes,
    String? topicId,
    String label = '',
  }) {
    final f = FocusSession(
      id: _id('f'),
      start: start,
      minutes: minutes,
      topicId: topicId,
      label: label,
    );
    state = state.copyWith(focus: [...state.focus, f]);
    unawaited(_repo.saveFocus(f));
  }

  /// Removes a course's details and deadlines (when its topic is deleted).
  void forgetCourse(String topicId) {
    state = state.copyWith(
      courses: [
        for (final c in state.courses)
          if (c.topicId != topicId) c,
      ],
      deadlines: [
        for (final d in state.deadlines)
          if (d.topicId != topicId) d,
      ],
    );
    unawaited(_repo.deleteCourse(topicId));
  }
}

/// Firestore for a signed-in account; the sample term when Firebase isn't
/// running (tests, previews); empty when signed out.
final plannerRepositoryProvider = Provider<PlannerRepository>((ref) {
  if (Firebase.apps.isEmpty) {
    return InMemoryPlannerRepository.sample(DateTime.now());
  }
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return InMemoryPlannerRepository();
  return FirestorePlannerRepository(FirebaseFirestore.instance, user.uid);
});

final plannerProvider = NotifierProvider<PlannerNotifier, PlannerState>(
  PlannerNotifier.new,
);

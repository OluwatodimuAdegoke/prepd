import 'package:flutter/material.dart';

/// A semester or quarter. Courses belong to one; classes repeat weekly
/// between [start] and [end], except during [breaks].
class Term {
  const Term({
    required this.id,
    required this.name,
    required this.start,
    required this.end,
    this.breaks = const [],
    this.archived = false,
  });

  final String id;
  final String name;
  final DateTime start;
  final DateTime end;
  final List<TermBreak> breaks;
  final bool archived;

  /// 1-based week of the term [day] falls in.
  int weekOf(DateTime day) => (daysBetween(start, day) ~/ 7) + 1;

  int get weekCount => (daysBetween(start, end) ~/ 7) + 1;

  bool isBreak(DateTime day) => breaks.any((b) => b.contains(day));

  bool contains(DateTime day) {
    final d = _dateOnly(day);
    return !d.isBefore(_dateOnly(start)) && !d.isAfter(_dateOnly(end));
  }

  Term copyWith({
    String? name,
    DateTime? start,
    DateTime? end,
    List<TermBreak>? breaks,
    bool? archived,
  }) => Term(
    id: id,
    name: name ?? this.name,
    start: start ?? this.start,
    end: end ?? this.end,
    breaks: breaks ?? this.breaks,
    archived: archived ?? this.archived,
  );
}

class TermBreak {
  const TermBreak(this.label, this.start, this.end);
  final String label;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime day) {
    final d = _dateOnly(day);
    return !d.isBefore(_dateOnly(start)) && !d.isAfter(_dateOnly(end));
  }
}

/// One weekly class time: [weekday] is 1 (Mon) to 7 (Sun), times are
/// minutes after midnight.
class Meeting {
  const Meeting({
    required this.weekday,
    required this.start,
    required this.end,
    this.room = '',
  });

  final int weekday;
  final int start;
  final int end;
  final String room;

  DateTime startOn(DateTime day) =>
      _dateOnly(day).add(Duration(minutes: start));
  DateTime endOn(DateTime day) => _dateOnly(day).add(Duration(minutes: end));
}

/// What a course is beyond its name and colour (which live on the Topic):
/// its term, section, teacher, weekly class times and grade weights.
class CourseInfo {
  const CourseInfo({
    required this.topicId,
    required this.termId,
    this.section = '',
    this.instructor = '',
    this.meetings = const [],
    this.weights = const [],
  });

  final String topicId;
  final String termId;
  final String section;
  final String instructor;
  final List<Meeting> meetings;
  final List<GradeWeight> weights;

  CourseInfo copyWith({
    String? section,
    String? instructor,
    List<Meeting>? meetings,
    List<GradeWeight>? weights,
  }) => CourseInfo(
    topicId: topicId,
    termId: termId,
    section: section ?? this.section,
    instructor: instructor ?? this.instructor,
    meetings: meetings ?? this.meetings,
    weights: weights ?? this.weights,
  );
}

class GradeWeight {
  const GradeWeight(this.label, this.percent);
  final String label;
  final double percent;
}

/// Each kind of thing on the calendar has its own icon and colour, so you
/// can tell an exam from a reading at a glance, whatever the course.
enum ItemType {
  classSession('Class', Icons.co_present_outlined),
  exam('Exam', Icons.assignment_turned_in_outlined),
  quiz('Quiz', Icons.quiz_outlined),
  assignment('Assignment', Icons.edit_outlined),
  project('Project', Icons.work_outline_rounded),
  reading('Reading', Icons.menu_book_outlined),
  task('Task', Icons.check_circle_outline_rounded),
  focus('Focus', Icons.timer_outlined);

  const ItemType(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Types you can pick for a deadline.
  static const deadlineTypes = [exam, quiz, assignment, project, reading, task];

  /// (tile background, icon colour) for dark and light themes.
  (Color, Color) colors({required bool light}) {
    final (Color c, Color deep) = switch (this) {
      classSession => (const Color(0xFF9FB4FF), const Color(0xFF3F53C4)),
      exam => (const Color(0xFFFF8FB3), const Color(0xFFB52C5C)),
      quiz => (const Color(0xFFD59BF0), const Color(0xFF8E3BB0)),
      assignment => (const Color(0xFFF2C26B), const Color(0xFF9A6400)),
      project => (const Color(0xFF6FD3F0), const Color(0xFF16708A)),
      reading => (const Color(0xFF8BE39B), const Color(0xFF2B7F3E)),
      task => (const Color(0xFFB8BEC9), const Color(0xFF4A515C)),
      focus => (const Color(0xFF3FD9B0), const Color(0xFF137A61)),
    };
    return light
        ? (Color.lerp(c, Colors.white, 0.7)!, deep)
        : (c.withValues(alpha: 0.16), c);
  }
}

/// Something due: an assignment, exam, quiz, project, reading or task.
class Deadline {
  const Deadline({
    required this.id,
    required this.topicId,
    required this.type,
    required this.title,
    this.due,
    this.endsAt,
    this.room = '',
    this.weight,
    this.done = false,
    this.reminders = const [Duration(days: 3), Duration(days: 1)],
    this.notes = '',
    this.source = '',
    this.needsCheck = false,
  });

  final String id;
  final String topicId;
  final ItemType type;
  final String title;

  /// Null when the syllabus says "TBA".
  final DateTime? due;

  /// When an exam or in-class item ends, if known.
  final DateTime? endsAt;
  final String room;

  /// Share of the course grade, 0–100; null when not stated.
  final double? weight;
  final bool done;
  final List<Duration> reminders;
  final String notes;

  /// Where it came from, e.g. "Syllabus, page 3"; empty when typed in.
  final String source;

  /// The syllabus reader wasn't sure (vague date, odd weight).
  final bool needsCheck;

  bool get tba => due == null;

  Deadline copyWith({
    String? title,
    ItemType? type,
    DateTime? due,
    bool clearDue = false,
    String? room,
    double? weight,
    bool? done,
    List<Duration>? reminders,
    String? notes,
    bool? needsCheck,
    String? topicId,
  }) => Deadline(
    id: id,
    topicId: topicId ?? this.topicId,
    type: type ?? this.type,
    title: title ?? this.title,
    due: clearDue ? null : (due ?? this.due),
    endsAt: endsAt,
    room: room ?? this.room,
    weight: weight ?? this.weight,
    done: done ?? this.done,
    reminders: reminders ?? this.reminders,
    notes: notes ?? this.notes,
    source: source,
    needsCheck: needsCheck ?? this.needsCheck,
  );
}

/// A focus (study) session, planned or done.
class FocusSession {
  const FocusSession({
    required this.id,
    required this.start,
    required this.minutes,
    this.topicId,
    this.deadlineId,
    this.label = '',
    this.done = false,
    this.pickups = 0,
  });

  final String id;
  final DateTime start;
  final int minutes;
  final String? topicId;
  final String? deadlineId;
  final String label;
  final bool done;

  /// Times the phone was picked up during it (flip to focus).
  final int pickups;
}

/// One row of a day's plan: a class, a focus session or a deadline.
class PlanEntry {
  const PlanEntry({
    required this.type,
    required this.time,
    required this.title,
    required this.subtitle,
    this.topicId,
    this.deadlineId,
    this.end,
    this.room = '',
  });

  final ItemType type;
  final DateTime time;
  final DateTime? end;
  final String title;
  final String subtitle;
  final String? topicId;
  final String? deadlineId;
  final String room;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime dateOnly(DateTime d) => _dateOnly(d);

/// Calendar-day steps. Adding Duration(days: n) adds 24-hour blocks, which
/// lands on the wrong day across a daylight-saving change; this keeps the
/// wall-clock time and moves the date.
extension DayMath on DateTime {
  DateTime plusDays(int n) =>
      DateTime(year, month, day + n, hour, minute, second, millisecond);
}

/// Whole calendar days from [from] to [to] (ignores the time of day and
/// daylight-saving changes).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

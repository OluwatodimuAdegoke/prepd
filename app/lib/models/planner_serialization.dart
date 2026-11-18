/// JSON for the planner (terms, course details, deadlines, focus), stored
/// in Firestore under users/{uid}. Lists of objects are lists of maps; no
/// list sits directly inside a list (Firestore can't store that).
library;

import 'planner.dart';

typedef Json = Map<String, dynamic>;

/// Dates arrive as DateTime (the repository converts Firestore Timestamps)
/// or ISO strings.
DateTime? _date(Object? v) => switch (v) {
  final DateTime d => d,
  final String s => DateTime.tryParse(s),
  _ => null,
};

double? _num(Object? v) => v is num ? v.toDouble() : null;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

Json termToJson(Term t) => {
  'name': t.name,
  'start': t.start,
  'end': t.end,
  'archived': t.archived,
  'breaks': [
    for (final b in t.breaks)
      {'label': b.label, 'start': b.start, 'end': b.end},
  ],
};

Term termFromJson(String id, Json j) => Term(
  id: id,
  name: j['name'] as String? ?? 'Term',
  start: _date(j['start']) ?? DateTime.now(),
  end: _date(j['end']) ?? DateTime.now(),
  archived: j['archived'] == true,
  breaks: [
    for (final b in (j['breaks'] as List? ?? const []))
      if (b is Map)
        TermBreak(
          b['label'] as String? ?? 'Break',
          _date(b['start']) ?? DateTime.now(),
          _date(b['end']) ?? DateTime.now(),
        ),
  ],
);

Json courseToJson(CourseInfo c) => {
  'termId': c.termId,
  'section': c.section,
  'instructor': c.instructor,
  'meetings': [
    for (final m in c.meetings)
      {'weekday': m.weekday, 'start': m.start, 'end': m.end, 'room': m.room},
  ],
  'weights': [
    for (final w in c.weights) {'label': w.label, 'percent': w.percent},
  ],
};

CourseInfo courseFromJson(String topicId, Json j) => CourseInfo(
  topicId: topicId,
  termId: j['termId'] as String? ?? '',
  section: j['section'] as String? ?? '',
  instructor: j['instructor'] as String? ?? '',
  meetings: [
    for (final m in (j['meetings'] as List? ?? const []))
      if (m is Map)
        Meeting(
          weekday: (m['weekday'] as num?)?.toInt().clamp(1, 7) ?? 1,
          start: (m['start'] as num?)?.toInt() ?? 0,
          end: (m['end'] as num?)?.toInt() ?? 0,
          room: m['room'] as String? ?? '',
        ),
  ],
  weights: [
    for (final w in (j['weights'] as List? ?? const []))
      if (w is Map)
        GradeWeight(w['label'] as String? ?? '', _num(w['percent']) ?? 0),
  ],
);

Json deadlineToJson(Deadline d) => {
  'topicId': d.topicId,
  'type': d.type.name,
  'title': d.title,
  'due': d.due,
  'endsAt': d.endsAt,
  'room': d.room,
  'weight': d.weight,
  'done': d.done,
  'reminders': [for (final r in d.reminders) r.inMinutes],
  'notes': d.notes,
  'source': d.source,
  'needsCheck': d.needsCheck,
};

Deadline deadlineFromJson(String id, Json j) => Deadline(
  id: id,
  topicId: j['topicId'] as String? ?? '',
  type: _enum(ItemType.values, j['type'], ItemType.task),
  title: j['title'] as String? ?? '',
  due: _date(j['due']),
  endsAt: _date(j['endsAt']),
  room: j['room'] as String? ?? '',
  weight: _num(j['weight']),
  done: j['done'] == true,
  reminders: [
    for (final r in (j['reminders'] as List? ?? const []))
      if (r is num) Duration(minutes: r.toInt()),
  ],
  notes: j['notes'] as String? ?? '',
  source: j['source'] as String? ?? '',
  needsCheck: j['needsCheck'] == true,
);

Json focusToJson(FocusSession f) => {
  'start': f.start,
  'minutes': f.minutes,
  'topicId': f.topicId,
  'deadlineId': f.deadlineId,
  'label': f.label,
  'done': f.done,
  if (f.pickups > 0) 'pickups': f.pickups,
};

FocusSession focusFromJson(String id, Json j) => FocusSession(
  id: id,
  start: _date(j['start']) ?? DateTime.now(),
  minutes: (j['minutes'] as num?)?.toInt() ?? 0,
  topicId: j['topicId'] as String?,
  deadlineId: j['deadlineId'] as String?,
  label: j['label'] as String? ?? '',
  done: j['done'] == true,
  pickups: (j['pickups'] as num?)?.toInt() ?? 0,
);

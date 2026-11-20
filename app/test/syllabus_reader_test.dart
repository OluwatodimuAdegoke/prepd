import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/models/planner.dart';
import 'package:prepd/services/syllabus_reader.dart';

void main() {
  test('server reply becomes course details and deadlines', () {
    final r = syllabusFromJson({
      'code': 'PHY 201',
      'name': 'Electricity and Magnetism',
      'instructor': 'Dr. Okoro',
      'section': '01',
      'meetings': [
        {'weekday': 1, 'start': 660, 'end': 710, 'room': 'PHYS 140'},
      ],
      'weights': [
        {'label': 'Final', 'percent': 30},
      ],
      'items': [
        {
          'type': 'exam',
          'title': 'Final exam',
          'date': '2026-12-10',
          'time': 480,
          'endTime': 600,
          'room': 'PHYS 110',
          'weight': 30,
          'page': 3,
          'unsure': false,
        },
        {
          'type': 'assignment',
          'title': 'HW 1',
          'date': '2026-09-01',
          'time': null,
          'endTime': null,
          'room': '',
          'weight': null,
          'page': 2,
          'unsure': false,
        },
        {
          'type': 'quiz',
          'title': 'Quiz 3',
          'date': '2026-10-01',
          'time': null,
          'page': 0,
          'unsure': false,
        },
        {'type': 'project', 'title': 'Project', 'date': '', 'unsure': true},
      ],
    });
    expect(r.code, 'PHY 201');
    expect(r.meetings.single.start, 660);
    expect(r.weights.single.percent, 30);
    expect(r.items.map((d) => d.title), [
      'HW 1', 'Quiz 3', 'Final exam', 'Project', // by date, undated last
    ]);
    final hw = r.items[0];
    expect(hw.due, DateTime(2026, 9, 1, 23, 59), reason: 'no time: end of day');
    expect(hw.needsCheck, isFalse);
    expect(hw.source, 'Syllabus, page 2');
    expect(r.items[1].needsCheck, isTrue, reason: 'a quiz with no time');
    final exam = r.items[2];
    expect(exam.type, ItemType.exam);
    expect(exam.due, DateTime(2026, 12, 10, 8));
    expect(exam.endsAt, DateTime(2026, 12, 10, 10));
    expect(exam.weight, 30);
    expect(r.items[3].due, isNull);
    expect(r.items[3].needsCheck, isTrue);
  });
}

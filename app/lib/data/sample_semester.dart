import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../models/planner.dart';
import '../providers/library_provider.dart';
import '../providers/planner_provider.dart';
import '../theme/app_colors.dart';
import 'mock_data.dart';

/// A full, made-up semester for trying the app on a real account: five
/// courses with class times and weights, about a hundred deadlines across
/// the term (most past ones done, a couple overdue), notes using every
/// block type, and three weeks of focus history plus planned sessions.
///
/// Everything it makes has an id starting with [prefix], so
/// [removeSampleSemester] deletes exactly that and nothing you added.
const prefix = 'sample-';

class SampleSemester {
  SampleSemester(this.now);

  final DateTime now;

  late final DateTime today = dateOnly(now);
  late final DateTime monday = today.plusDays(-(today.weekday - 1));

  /// Twelve weeks in, five to go.
  late final Term term = Term(
    id: '${prefix}term',
    name: 'Sample term',
    start: monday.plusDays(-(7 * 12)),
    end: monday.plusDays(7 * 4 + 4),
    breaks: [TermBreak('Break', monday.plusDays(9), monday.plusDays(13))],
  );

  static Topic _topic(String id, String code, String name, Color c) =>
      Topic(id: '$prefix$id', code: code, name: name, color: c);

  late final topics = [
    _topic('mat', 'MAT 472', 'Numerical Analysis', AppColors.topicColors[2]),
    _topic('csc211', 'CSC 211', 'Data Structures', AppColors.topicColors[1]),
    _topic('csc414', 'CSC 414', 'Operating Systems', AppColors.topicColors[0]),
    _topic('bio', 'BIO 101', 'Intro Biology', AppColors.topicColors[5]),
    _topic('his', 'HIS 150', 'World History', AppColors.topicColors[3]),
  ];

  static Meeting _m(int day, int h, int min, int len, String room) => Meeting(
    weekday: day,
    start: h * 60 + min,
    end: h * 60 + min + len,
    room: room,
  );

  late final courses = [
    CourseInfo(
      topicId: '${prefix}mat',
      termId: term.id,
      section: '02',
      instructor: 'Dr. A. Rivera',
      meetings: [_m(1, 10, 0, 75, 'SCI 204'), _m(3, 10, 0, 75, 'SCI 204')],
      weights: const [
        GradeWeight('Homework', 25),
        GradeWeight('Quizzes', 15),
        GradeWeight('Midterms', 25),
        GradeWeight('Final', 35),
      ],
    ),
    CourseInfo(
      topicId: '${prefix}csc211',
      termId: term.id,
      section: '01',
      instructor: 'Prof. K. Osei',
      meetings: [
        _m(1, 9, 0, 50, 'ENG 105'),
        _m(3, 9, 0, 50, 'ENG 105'),
        _m(5, 9, 0, 50, 'ENG 105'),
        _m(4, 15, 0, 110, 'ENG 220 (lab)'),
      ],
      weights: const [
        GradeWeight('Labs', 30),
        GradeWeight('Project', 15),
        GradeWeight('Midterms', 25),
        GradeWeight('Final', 30),
      ],
    ),
    CourseInfo(
      topicId: '${prefix}csc414',
      termId: term.id,
      section: '03',
      instructor: 'Dr. M. Chen',
      meetings: [_m(2, 10, 0, 75, 'ENG 210'), _m(4, 10, 0, 75, 'ENG 210')],
      weights: const [
        GradeWeight('Projects', 40),
        GradeWeight('Midterms', 30),
        GradeWeight('Final', 30),
      ],
    ),
    CourseInfo(
      topicId: '${prefix}bio',
      termId: term.id,
      instructor: 'Dr. L. Adeyemi',
      meetings: [
        _m(2, 14, 0, 75, 'LIFE 120'),
        _m(4, 14, 0, 75, 'LIFE 120'),
        _m(5, 13, 0, 120, 'LIFE 015 (lab)'),
      ],
      weights: const [
        GradeWeight('Lab reports', 30),
        GradeWeight('Readings', 10),
        GradeWeight('Midterm', 25),
        GradeWeight('Final', 35),
      ],
    ),
    CourseInfo(
      topicId: '${prefix}his',
      termId: term.id,
      section: '05',
      instructor: 'Prof. S. Mensah',
      meetings: [_m(1, 13, 0, 75, 'HUM 12'), _m(3, 13, 0, 75, 'HUM 12')],
      weights: const [
        GradeWeight('Essays', 40),
        GradeWeight('Readings', 10),
        GradeWeight('Midterm', 20),
        GradeWeight('Final', 30),
      ],
    ),
  ];

  /// Day [weekday] (1 = Mon) of term week [week] (1-based) at [h]:[min].
  DateTime _at(int week, int weekday, int h, [int min = 0]) => DateTime(
    term.start.year,
    term.start.month,
    term.start.day + (week - 1) * 7 + weekday - 1,
    h,
    min,
  );

  int get _thisWeek => term.weekOf(today);

  late final List<Deadline> deadlines = _deadlines();

  List<Deadline> _deadlines() {
    final out = <Deadline>[];
    var n = 0;
    void add(
      String course,
      ItemType type,
      String title,
      DateTime? due, {
      double? weight,
      String room = '',
      bool exam = false,
      bool tba = false,
      bool check = false,
    }) {
      final past = due != null && due.isBefore(now);
      // Most past work is done; leave the odd one overdue.
      final overdue = past && n % 23 == 7;
      out.add(
        Deadline(
          id: '${prefix}d${n++}',
          topicId: '$prefix$course',
          type: type,
          title: title,
          due: tba ? null : due,
          room: room,
          weight: weight,
          done: past && !overdue,
          needsCheck: check,
          source: n.isEven ? 'Syllabus, page ${1 + n % 4}' : '',
          reminders: exam
              ? const [Duration(days: 3), Duration(days: 1), Duration(hours: 2)]
              : const [Duration(days: 1)],
        ),
      );
    }

    const weeks = 17;
    final topicsHw = [
      'Floating point',
      'Root finding',
      'Newton’s method',
      'Fixed points',
      'Linear systems',
      'LU factorisation',
      'Iterative solvers',
      'Interpolation',
      'Splines',
      'Least squares',
      'Quadrature',
      'Numerical ODEs',
      'Runge–Kutta',
      'Stiff systems',
      'Eigenvalues',
      'Review',
    ];
    for (var w = 1; w <= 16; w++) {
      add(
        'mat',
        ItemType.assignment,
        'Homework $w: ${topicsHw[w - 1]}',
        _at(w, 5, 23, 59),
        weight: 25 / 16,
      );
      if (w % 3 == 0) {
        add(
          'mat',
          ItemType.quiz,
          'Quiz ${w ~/ 3}',
          _at(w, 3, 10),
          weight: 3,
          room: 'SCI 204',
        );
      }
    }
    add(
      'mat',
      ItemType.quiz,
      'Quiz 6: eigenvalues',
      null,
      weight: 3,
      tba: true,
      check: true,
    );
    add(
      'mat',
      ItemType.exam,
      'Midterm 1',
      _at(7, 1, 10),
      weight: 12.5,
      room: 'SCI 204',
      exam: true,
    );
    add(
      'mat',
      ItemType.exam,
      'Midterm 2',
      _at(_thisWeek + 1, 2, 10),
      weight: 12.5,
      room: 'SCI 204',
      exam: true,
    );
    add(
      'mat',
      ItemType.exam,
      'Final exam',
      _at(weeks, 4, 8),
      weight: 35,
      room: 'SCI 110',
      exam: true,
    );

    const labs = [
      'Arrays',
      'Linked lists',
      'Stacks and queues',
      'Recursion',
      'Sorting',
      'Binary search trees',
      'AVL trees',
      'Heaps',
      'Hash tables',
      'Graphs: BFS',
      'Graphs: DFS',
      'Shortest paths',
      'Minimum spanning trees',
      'Tries',
      'Dynamic programming',
      'Review',
    ];
    for (var w = 1; w <= 16; w++) {
      add(
        'csc211',
        ItemType.assignment,
        'Lab $w: ${labs[w - 1]}',
        _at(w, 4, 23, 59),
        weight: 30 / 16,
      );
    }
    add(
      'csc211',
      ItemType.project,
      'Project: route planner',
      _at(_thisWeek + 2, 5, 23, 59),
      weight: 15,
    );
    add(
      'csc211',
      ItemType.exam,
      'Midterm',
      _at(8, 3, 9),
      weight: 12.5,
      room: 'ENG 105',
      exam: true,
    );
    add(
      'csc211',
      ItemType.exam,
      'Midterm 2',
      _at(_thisWeek, 5, 9),
      weight: 12.5,
      room: 'ENG 105',
      exam: true,
    );
    add(
      'csc211',
      ItemType.exam,
      'Final exam',
      _at(weeks, 2, 13),
      weight: 30,
      room: 'ENG 001',
      exam: true,
    );

    const projects = [
      'Shell',
      'Threads',
      'Scheduler',
      'Virtual memory',
      'File system',
    ];
    for (var i = 0; i < projects.length; i++) {
      add(
        'csc414',
        ItemType.project,
        'Project ${i + 1}: ${projects[i]}',
        _at(3 + i * 3, 5, 23, 59),
        weight: 8,
      );
    }
    add(
      'csc414',
      ItemType.exam,
      'Midterm 1',
      _at(6, 2, 10),
      weight: 15,
      room: 'ENG 210',
      exam: true,
    );
    add(
      'csc414',
      ItemType.exam,
      'Midterm 2',
      _at(_thisWeek + 1, 4, 10),
      weight: 15,
      room: 'ENG 210',
      exam: true,
    );
    add(
      'csc414',
      ItemType.exam,
      'Final exam',
      _at(weeks, 3, 10),
      weight: 30,
      room: 'ENG 210',
      exam: true,
    );

    for (var w = 1; w <= 16; w++) {
      add('bio', ItemType.reading, 'Read chapter $w', _at(w, 2, 14));
      if (w.isEven) {
        add(
          'bio',
          ItemType.assignment,
          'Lab report ${w ~/ 2}',
          _at(w, 5, 17),
          weight: 30 / 8,
        );
      }
    }
    add(
      'bio',
      ItemType.exam,
      'Midterm',
      _at(9, 4, 14),
      weight: 25,
      room: 'LIFE 120',
      exam: true,
    );
    add(
      'bio',
      ItemType.exam,
      'Final exam',
      _at(weeks, 5, 9),
      weight: 35,
      room: 'LIFE 120',
      exam: true,
    );

    const essays = ['The Silk Road', 'Empires and trade', 'Revolutions'];
    for (var w = 1; w <= 16; w++) {
      add('his', ItemType.reading, 'Reading: week $w', _at(w, 1, 12));
    }
    for (var i = 0; i < essays.length; i++) {
      add(
        'his',
        ItemType.assignment,
        'Essay ${i + 1}: ${essays[i]}',
        _at(4 + i * 5, 3, 23, 59),
        weight: 40 / 3,
      );
    }
    add(
      'his',
      ItemType.exam,
      'Midterm',
      _at(8, 1, 13),
      weight: 20,
      room: 'HUM 12',
      exam: true,
    );
    add(
      'his',
      ItemType.exam,
      'Final exam',
      _at(weeks, 1, 9),
      weight: 30,
      room: 'HUM 4',
      exam: true,
    );
    add(
      'his',
      ItemType.task,
      'Pick essay 3 topic',
      DateTime(today.year, today.month, today.day + 1, 17),
    );
    return out;
  }

  late final List<FocusSession> focus = _focus();

  List<FocusSession> _focus() {
    final out = <FocusSession>[];
    final ids = [for (final t in topics) t.id];
    var n = 0;
    // Three weeks of history, most evenings.
    for (var d = 21; d >= 1; d--) {
      if (d % 7 == 6) continue;
      final day = today.plusDays(-(d));
      final topicId = ids[d % ids.length];
      final code = topics[d % ids.length].code;
      out.add(
        FocusSession(
          id: '${prefix}f${n++}',
          start: day.add(Duration(hours: 18 + d % 3)),
          minutes: [25, 50, 50, 90][d % 4],
          topicId: topicId,
          label: 'Study $code',
          done: true,
        ),
      );
    }
    // Planned ahead.
    for (final (days, hour, i, mins) in [
      (0, 16, 0, 50),
      (1, 19, 1, 50),
      (2, 18, 2, 90),
      (4, 15, 0, 50),
    ]) {
      out.add(
        FocusSession(
          id: '${prefix}f${n++}',
          start: DateTime(today.year, today.month, today.day + days, hour),
          minutes: mins,
          topicId: ids[i],
          label: 'Review ${topics[i].code}',
        ),
      );
    }
    return out;
  }

  /// The sample notes (every block type) moved into the sample courses,
  /// plus a written note per course.
  late final List<Note> notes = _notes();

  static Note _rehome(Note n, String id, String topicId, {String? title}) =>
      withoutCharts(
        Note(
          id: id,
          topicId: topicId,
          title: title ?? n.title,
          createdAt: n.createdAt,
          slideCount: n.slideCount,
          keyPoints: n.keyPoints,
          sections: n.sections,
          tags: n.tags,
          cards: n.cards,
          status: n.status,
          keep: n.keep,
        ),
      );

  List<Note> _notes() {
    final out = <Note>[];
    final mock = MockData.notes();
    const home = {
      'n-cpu': 'csc414',
      'n-ll': 'csc211',
      'n-newton': 'mat',
      'n-cell': 'bio',
    };
    for (final n in mock) {
      final course = home[n.id];
      if (course == null) continue;
      out.add(_rehome(n, '$prefix${n.id}', '$prefix$course'));
    }
    out.add(
      _rehome(
        MockData.pageReplacement('x'),
        '${prefix}n-paging',
        '${prefix}csc414',
      ),
    );
    var i = 0;
    for (final t in topics) {
      out.add(
        Note(
          id: '${prefix}n-written-${i++}',
          topicId: t.id,
          title: '${t.code} week ${_thisWeek - 1} summary',
          createdAt: today.plusDays(-(2 + i)),
          slideCount: 0,
          keyPoints: const [],
          keep: KeepChoice.noteOnly,
          tags: const ['summary'],
          sections: [
            NoteSection(
              title: 'Main ideas',
              expanded: true,
              blocks: [
                ParagraphBlock(
                  id: '${t.id}-p1',
                  text:
                      'Written after class: the **three things** to remember from this week, with ==the exam hint== highlighted.',
                  edited: true,
                ),
                ListBlock(
                  id: '${t.id}-l1',
                  items: const [
                    'Start with the definition, then one example',
                    'Know when the method fails',
                    'Redo the worked example from Wednesday',
                  ],
                  edited: true,
                ),
                CalloutBlock(
                  id: '${t.id}-c1',
                  kind: CalloutKind.keyPoints,
                  lines: [
                    '${t.code}: the midterm covers weeks 7 to ${_thisWeek - 1}',
                  ],
                  edited: true,
                ),
              ],
            ),
            NoteSection(
              title: 'Questions to ask',
              blocks: [
                ListBlock(
                  id: '${t.id}-l2',
                  ordered: true,
                  items: const [
                    'Is the formula sheet allowed?',
                    'Will the review session be recorded?',
                  ],
                  edited: true,
                ),
              ],
            ),
          ],
        ),
      );
    }
    return out;
  }
}

/// Writes the sample semester to your account and selects its term.
Future<void> fillSampleSemester(WidgetRef ref) async {
  final s = SampleSemester(DateTime.now());
  final lib = ref.read(libraryRepositoryProvider);
  final planner = ref.read(plannerRepositoryProvider);
  for (final t in s.topics) {
    await lib.saveTopic(t);
  }
  for (final n in s.notes) {
    await lib.saveNote(n);
  }
  ref.read(plannerProvider.notifier).setTerm(s.term);
  for (final c in s.courses) {
    await planner.saveCourse(c);
  }
  await planner.saveDeadlines(s.deadlines);
  for (final f in s.focus) {
    await planner.saveFocus(f);
  }
}

/// Deletes everything [fillSampleSemester] made (ids starting with
/// "sample-"), and nothing else.
Future<void> removeSampleSemester(WidgetRef ref) async {
  final libState = ref.read(libraryProvider);
  final plan = ref.read(plannerProvider);
  final lib = ref.read(libraryRepositoryProvider);
  final planner = ref.read(plannerRepositoryProvider);
  for (final t in libState.topics.where((t) => t.id.startsWith(prefix))) {
    await lib.deleteTopic(t.id);
    await planner.deleteCourse(t.id);
  }
  for (final d in plan.deadlines.where((d) => d.id.startsWith(prefix))) {
    await planner.deleteDeadline(d.id);
  }
  for (final f in plan.focus.where((f) => f.id.startsWith(prefix))) {
    await planner.deleteFocus(f.id);
  }
  for (final t in plan.terms.where((t) => t.id.startsWith(prefix))) {
    await planner.deleteTerm(t.id);
  }
}

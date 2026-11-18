import '../models/planner.dart';
import '../providers/planner_provider.dart';

/// A believable term around [now], for the frontend phase: four courses
/// with class times, a dozen deadlines and some focus sessions. Uses the
/// sample topic ids from MockData (t-ma, t-ds, t-os, t-bio).
abstract final class PlannerSample {
  static PlannerState state(DateTime now) {
    final today = dateOnly(now);
    final monday = today.plusDays(-(today.weekday - 1));
    final start = monday.plusDays(-(7 * 12));
    final term = Term(
      id: 'term-fall',
      name: 'Fall ${start.year}',
      start: start,
      end: start.plusDays(7 * 16 + 4),
      breaks: [TermBreak('Break', monday.plusDays(16), monday.plusDays(20))],
    );

    DateTime at(int days, int hour, [int minute = 0]) =>
        DateTime(today.year, today.month, today.day + days, hour, minute);
    Meeting m(int weekday, int h, int min, int len, String room) => Meeting(
      weekday: weekday,
      start: h * 60 + min,
      end: h * 60 + min + len,
      room: room,
    );

    return PlannerState(
      currentTermId: term.id,
      terms: [term],
      courses: [
        CourseInfo(
          topicId: 't-ma',
          termId: term.id,
          section: '02',
          instructor: 'Dr. A. Rivera',
          meetings: [m(1, 10, 0, 75, 'SCI 204'), m(3, 10, 0, 75, 'SCI 204')],
          weights: const [
            GradeWeight('Homework', 25),
            GradeWeight('Quizzes', 15),
            GradeWeight('Midterm', 25),
            GradeWeight('Final', 35),
          ],
        ),
        CourseInfo(
          topicId: 't-ds',
          termId: term.id,
          section: '01',
          instructor: 'Prof. K. Osei',
          meetings: [
            m(1, 9, 0, 50, 'ENG 105'),
            m(3, 9, 0, 50, 'ENG 105'),
            m(5, 9, 0, 50, 'ENG 105'),
          ],
          weights: const [
            GradeWeight('Labs', 40),
            GradeWeight('Midterm', 25),
            GradeWeight('Final', 35),
          ],
        ),
        CourseInfo(
          topicId: 't-os',
          termId: term.id,
          section: '03',
          instructor: 'Dr. M. Chen',
          meetings: [m(2, 10, 0, 75, 'ENG 210'), m(4, 10, 0, 75, 'ENG 210')],
          weights: const [
            GradeWeight('Projects', 40),
            GradeWeight('Midterms', 40),
            GradeWeight('Participation', 20),
          ],
        ),
        CourseInfo(
          topicId: 't-bio',
          termId: term.id,
          instructor: 'Dr. L. Adeyemi',
          meetings: [m(2, 14, 0, 75, 'LIFE 120'), m(4, 14, 0, 75, 'LIFE 120')],
        ),
      ],
      deadlines: [
        Deadline(
          id: 'd-lab5',
          topicId: 't-ds',
          type: ItemType.assignment,
          title: 'Lab 5: hash tables',
          due: at(0, 23, 59),
          weight: 4,
          source: 'Syllabus, page 2',
        ),
        Deadline(
          id: 'd-read9',
          topicId: 't-bio',
          type: ItemType.reading,
          title: 'Read chapter 9',
          due: at(1, 14),
        ),
        Deadline(
          id: 'd-proj3',
          topicId: 't-os',
          type: ItemType.project,
          title: 'Project 3: scheduler',
          due: at(2, 23, 59),
          weight: 10,
        ),
        Deadline(
          id: 'd-hw8',
          topicId: 't-ma',
          type: ItemType.assignment,
          title: 'Homework 8: splines',
          due: at(2, 23, 59),
          weight: 2.5,
          source: 'Syllabus, page 4',
        ),
        Deadline(
          id: 'd-mid',
          topicId: 't-ma',
          type: ItemType.exam,
          title: 'Midterm',
          due: at(6, 10),
          endsAt: at(6, 11, 15),
          room: 'SCI 204',
          weight: 25,
          source: 'Syllabus, page 3',
          reminders: const [
            Duration(days: 3),
            Duration(days: 1),
            Duration(hours: 2),
          ],
        ),
        Deadline(
          id: 'd-os-mid2',
          topicId: 't-os',
          type: ItemType.exam,
          title: 'Midterm 2',
          due: at(9, 10),
          room: 'ENG 210',
          weight: 20,
        ),
        const Deadline(
          id: 'd-quiz4',
          topicId: 't-ma',
          type: ItemType.quiz,
          title: 'Quiz 4: interpolation',
          weight: 3,
          source: 'Syllabus, page 4',
          needsCheck: true,
        ),
        Deadline(
          id: 'd-final',
          topicId: 't-ma',
          type: ItemType.exam,
          title: 'Final exam',
          due: at(29, 8),
          room: 'SCI 110',
          weight: 35,
        ),
        Deadline(
          id: 'd-quiz3',
          topicId: 't-ma',
          type: ItemType.quiz,
          title: 'Quiz 3: least squares',
          due: at(-7, 10),
          weight: 3,
          done: true,
        ),
        Deadline(
          id: 'd-lab4',
          topicId: 't-ds',
          type: ItemType.assignment,
          title: 'Lab 4: heaps',
          due: at(-5, 23, 59),
          weight: 4,
          done: true,
        ),
      ],
      focus: [
        FocusSession(
          id: 'f1',
          start: at(-2, 19),
          minutes: 70,
          topicId: 't-ma',
          label: 'Homework 7',
          done: true,
        ),
        FocusSession(
          id: 'f2',
          start: at(-1, 20),
          minutes: 40,
          topicId: 't-os',
          label: 'Project 3',
          done: true,
        ),
        FocusSession(
          id: 'f3',
          start: at(0, 16),
          minutes: 50,
          topicId: 't-ma',
          label: 'Midterm review',
        ),
      ],
    );
  }
}

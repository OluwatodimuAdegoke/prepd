import 'package:flutter_test/flutter_test.dart';
import 'package:prepd/data/planner_sample.dart';
import 'package:prepd/services/reminders.dart';

void main() {
  // Wednesday 9:00 in the sample term.
  final now = DateTime(2026, 11, 18, 9);
  final plan = PlannerSample.state(now);
  const codes = {
    't-ma': 'MAT 472',
    't-ds': 'CSC 211',
    't-os': 'CSC 414',
    't-bio': 'BIO 101',
  };
  final reminders = planReminders(plan, (id) => codes[id], now);

  test('the midterm gets 3-day, 1-day and 2-hour reminders', () {
    final mid = reminders.where((r) => r.route == '/deadline/d-mid').toList();
    expect(mid.map((r) => r.title), [
      'MAT 472 Midterm in 3 days',
      'MAT 472 Midterm tomorrow',
      'MAT 472 Midterm in 2 hours',
    ]);
    expect(mid.first.at, DateTime(2026, 11, 21, 10));
    expect(mid.first.body, contains('SCI 204'));
  });

  test('nothing in the past, done, TBA or for a deleted course', () {
    expect(reminders.every((r) => r.at.isAfter(now)), isTrue);
    expect(reminders.any((r) => r.route == '/deadline/d-quiz3'), isFalse);
    expect(reminders.any((r) => r.route == '/deadline/d-quiz4'), isFalse);
    final noBio = planReminders(
      plan,
      (id) => id == 't-bio' ? null : codes[id],
      now,
    );
    expect(noBio.any((r) => r.route == '/deadline/d-read9'), isFalse);
  });

  test('a planned focus session nudges when it starts', () {
    final f = reminders.where((r) => r.route == '/study').single;
    expect(f.title, 'Time to focus: Midterm review');
    expect(f.at, DateTime(2026, 11, 18, 16));
  });

  test('soonest first, ids stable, capped', () {
    final times = reminders.map((r) => r.at).toList();
    expect([...times]..sort(), times);
    final again = planReminders(plan, (id) => codes[id], now);
    expect(again.map((r) => r.id), reminders.map((r) => r.id));
    expect(reminders.map((r) => r.id).toSet().length, reminders.length);
    expect(planReminders(plan, (id) => codes[id], now, limit: 3), hasLength(3));
  });

  test('labels read naturally', () {
    expect(inLabel(const Duration(days: 1)), 'tomorrow');
    expect(inLabel(const Duration(days: 7)), 'in 7 days');
    expect(inLabel(const Duration(hours: 1)), 'in 1 hour');
    expect(inLabel(const Duration(minutes: 45)), 'in 45 minutes');
  });
}

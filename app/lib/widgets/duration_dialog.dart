import 'package:flutter/material.dart';

/// Asks for an amount of time: a number and a unit. Returns null if
/// cancelled. [units] picks which units are offered.
Future<Duration?> askDuration(
  BuildContext context, {
  required String title,
  String action = 'Set',
  List<TimeUnit> units = TimeUnit.values,
  TimeUnit initialUnit = TimeUnit.minutes,
  int max = 999,
}) {
  final amount = TextEditingController();
  var unit = initialUnit;
  return showDialog<Duration>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setState) {
        Duration? value() {
          final n = int.tryParse(amount.text.trim());
          if (n == null || n <= 0 || n > max) return null;
          return switch (unit) {
            TimeUnit.minutes => Duration(minutes: n),
            TimeUnit.hours => Duration(hours: n),
            TimeUnit.days => Duration(days: n),
          };
        }

        return AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('duration-amount'),
                controller: amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'How many'),
                onChanged: (_) => setState(() {}),
              ),
              if (units.length > 1) ...[
                const SizedBox(height: 12),
                SegmentedButton<TimeUnit>(
                  segments: [
                    for (final u in units)
                      ButtonSegment(value: u, label: Text(u.label)),
                  ],
                  selected: {unit},
                  onSelectionChanged: (s) => setState(() => unit = s.first),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: value() == null
                  ? null
                  : () => Navigator.pop(dialog, value()),
              child: Text(action),
            ),
          ],
        );
      },
    ),
  ).whenComplete(amount.dispose);
}

enum TimeUnit {
  minutes('Minutes'),
  hours('Hours'),
  days('Days');

  const TimeUnit(this.label);
  final String label;
}

/// "2 hours before", "45 minutes before", "3 days before".
String beforeLabel(Duration d) {
  String n(int v, String unit) => '$v $unit${v == 1 ? '' : 's'} before';
  if (d.inMinutes % (60 * 24) == 0) {
    final days = d.inDays;
    return days == 7 ? '1 week before' : n(days, 'day');
  }
  if (d.inMinutes % 60 == 0) return n(d.inHours, 'hour');
  return n(d.inMinutes, 'minute');
}

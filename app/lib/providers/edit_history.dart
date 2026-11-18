import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';

/// Undo and redo for note edits: up to [limit] earlier versions per note.
/// The state is just how many steps each way are available, so buttons
/// rebuild when it changes; the versions themselves stay private.
class EditHistory extends Notifier<Map<String, (int undo, int redo)>> {
  static const limit = 50;

  final _undo = <String, List<Note>>{};
  final _redo = <String, List<Note>>{};

  @override
  Map<String, (int, int)> build() => const {};

  void _publish(String id) =>
      state = {...state, id: (_undo[id]?.length ?? 0, _redo[id]?.length ?? 0)};

  /// Remembers [before] as the version to go back to. A new edit clears
  /// anything you could redo.
  void record(Note before) {
    final stack = _undo.putIfAbsent(before.id, () => []);
    stack.add(before);
    if (stack.length > limit) stack.removeAt(0);
    _redo[before.id]?.clear();
    _publish(before.id);
  }

  /// The version to restore, given the [current] one; null if none.
  Note? undo(Note current) {
    final stack = _undo[current.id];
    if (stack == null || stack.isEmpty) return null;
    final previous = stack.removeLast();
    _redo.putIfAbsent(current.id, () => []).add(current);
    _publish(current.id);
    return previous;
  }

  Note? redo(Note current) {
    final stack = _redo[current.id];
    if (stack == null || stack.isEmpty) return null;
    final next = stack.removeLast();
    _undo.putIfAbsent(current.id, () => []).add(current);
    _publish(current.id);
    return next;
  }
}

final editHistoryProvider =
    NotifierProvider<EditHistory, Map<String, (int, int)>>(EditHistory.new);

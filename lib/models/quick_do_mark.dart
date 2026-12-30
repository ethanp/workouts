import 'package:workouts/models/quick_do.dart';

/// A quick-do marked done. One per slot per day, so [id] is the slot's.
class const QuickDoMark({
  required final String id,
  required final QuickDo move,
  required final DateTime doneAt,
}) {
  /// Null when the stored move is from a newer build.
  static QuickDoMark? tryFromRow(Map<String, Object?> row) {
    final move = QuickDo.values.asNameMap()[row['move']];
    if (move == null) return null;
    return QuickDoMark(
      id: row['id']! as String,
      move: move,
      doneAt: DateTime.parse(row['done_at']! as String),
    );
  }

  Map<String, Object?> toRow() => {
    'id': id,
    'move': move.name,
    'done_at': doneAt.toUtc().toIso8601String(),
  };
}

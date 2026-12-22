import 'package:collection/collection.dart';
import 'package:workouts/balance/training_history.dart';

/// Coming back after time away.
class const ReturnAfterGap(final int daysAway) {
  static const shortestGapDays = 21;

  static ReturnAfterGap? fromHistory(TrainingHistory history) {
    final lastLogged = history.sessions.lastWhereOrNull(
      (session) => session.blocks.any((block) => block.logs.isNotEmpty),
    );
    if (lastLogged == null) return null;
    final daysAway = history.daysAgo(lastLogged.startedAt);
    if (daysAway < shortestGapDays) return null;
    return ReturnAfterGap(daysAway);
  }

  int get weeksAway => daysAway ~/ 7;

  String get sentence =>
      'It has been $weeksAway weeks since your last session, '
      'so today starts lighter.';
}

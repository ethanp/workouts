import 'package:collection/collection.dart';
import 'package:workouts/features/active_session/block_progress.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The exercise being done now, and the block it is in.
class const CurrentExercise({
  required final SessionBlock block,
  required final WorkoutExercise exercise,
}) {
  /// Null once every exercise is finished. Exercises may be done out of order,
  /// so what was last touched wins over the planned order:
  ///
  /// 1. the exercise whose timer is active,
  /// 2. the exercise of the last logged set,
  /// 3. the first unfinished one in that set's block,
  /// 4. the first unfinished one in the session.
  ///
  /// A finished or early-stopped exercise is never current.
  static CurrentExercise? of(
    Session session, {
    required BlockProgress Function(SessionBlock block) progressOf,
    required ActiveTimerRecord? activeTimer,
  }) {
    final lastLog = session.blocks
        .expand((block) => block.logs)
        .where((log) => log.loggedAt != null)
        .sortedBy((log) => log.loggedAt!)
        .lastOrNull;

    CurrentExercise? unfinished({String? blockId, String? exerciseId}) {
      for (final block in session.blocks) {
        if (blockId != null && block.id != blockId) continue;
        for (final progress in progressOf(block).exerciseProgress) {
          if (progress.isComplete) continue;
          if (exerciseId != null && progress.exercise.id != exerciseId) {
            continue;
          }
          return CurrentExercise(block: block, exercise: progress.exercise);
        }
      }
      return null;
    }

    if (activeTimer != null && activeTimer.sessionId == session.id) {
      final timed = unfinished(
        blockId: activeTimer.blockId,
        exerciseId: activeTimer.exerciseId,
      );
      if (timed != null) return timed;
    }
    if (lastLog != null) {
      final sameBlock =
          unfinished(
            blockId: lastLog.sessionBlockId,
            exerciseId: lastLog.exerciseId,
          ) ??
          unfinished(blockId: lastLog.sessionBlockId);
      if (sameBlock != null) return sameBlock;
    }
    return unfinished();
  }

  ExerciseSetPlanContext get plan =>
      ExerciseSetPlanContext(block: block, exercise: exercise);
}

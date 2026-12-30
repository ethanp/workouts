import 'package:collection/collection.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';

/// What beat the last time, in a session just finished.
class const SessionImprovements({
  required final TrainingHistory history,
  required final Session finished,
}) {
  List<String> get lines => [
    for (final performance in ExercisePerformance.allIn(finished))
      ?_line(performance),
  ];

  String? _line(ExercisePerformance performance) {
    final previous = history.performancesByExercise[performance.key]
        ?.lastWhereOrNull(
          (earlier) =>
              earlier.sessionId != finished.id &&
              earlier.performedAt.isBefore(finished.startedAt),
        );
    if (previous == null) return null;
    final exercise = performance.exercise;
    final unit = exercise.weightUnit;

    final strongest = performance.strongestSet;
    final previousStrongest = previous.strongestSet;
    if (strongest != null || previousStrongest != null) {
      if (strongest == null || previousStrongest == null) return null;
      if (strongest.estimatedStrengthKilograms! <=
          previousStrongest.estimatedStrengthKilograms! + 0.05) {
        return null;
      }
      return '${exercise.name}: ${strongest.label(unit)}, '
          'up from ${previousStrongest.label(unit)}.';
    }

    if (exercise.modality == ExerciseModality.reps) {
      final reps = _most(performance, (performed) => performed.reps);
      final previousReps = _most(previous, (performed) => performed.reps);
      if (reps == null || previousReps == null || reps <= previousReps) {
        return null;
      }
      return '${exercise.name}: $reps reps, up from $previousReps.';
    }
    if (exercise.modality == ExerciseModality.hold) {
      int? seconds(PerformedSet performed) => performed.duration?.inSeconds;
      final held = _most(performance, seconds);
      final previousHeld = _most(previous, seconds);
      if (held == null || previousHeld == null || held <= previousHeld) {
        return null;
      }
      return '${exercise.name}: $held s, up from $previousHeld s.';
    }
    return null;
  }

  static int? _most(
    ExercisePerformance performance,
    int? Function(PerformedSet performed) measure,
  ) => performance.workingSets.map(measure).nonNulls.maxOrNull;
}

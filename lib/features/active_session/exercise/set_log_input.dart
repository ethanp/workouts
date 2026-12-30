import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

class const SetLogInput({
  final Weight? weight,
  final int? reps,
  final Duration? duration,
  final int? unitRemaining,
}) {
  /// Default editor values for the *next* set on an exercise.
  ///
  /// Once the user has dialed in real values for a set, the next set
  /// defaults to those rather than snapping back to the plan — applies to
  /// every numeric field the editor exposes (weight, reps, duration). The
  /// only field that stays plan-driven is [unitRemaining], which is a
  /// rep-style countdown read off the prescription, not something the user
  /// adjusts per-set.
  factory forNextSet({
    required WorkoutExercise exercise,
    PlannedSet? plannedSet,
    SessionSetLog? priorLog,
  }) {
    return SetLogInput(
      weight: exercise.setMetrics.supportsAddedWeight
          ? priorLog?.weight ?? plannedSet?.weight
          : null,
      reps:
          priorLog?.reps ??
          plannedSet?.reps ??
          (exercise.setMetrics.tracksReps ? 1 : null),
      duration: exercise.setMetrics.tracksDuration
          ? priorLog?.duration ?? plannedSet?.duration ?? exercise.workDuration
          : null,
      unitRemaining: plannedSet?.unitRemaining,
    );
  }

  /// Exactly what [log] saved.
  factory repeating(SessionSetLog log) => SetLogInput(
    weight: log.weight,
    reps: log.reps,
    duration: log.duration,
    unitRemaining: log.unitRemaining,
  );

  factory fromJson(Map<String, dynamic> json) {
    final num? kilograms = json['weightKilograms'] as num?;
    final int? milliseconds = json['durationMilliseconds'] as int?;
    return SetLogInput(
      weight: kilograms == null ? null : Weight.kilograms(kilograms.toDouble()),
      reps: json['reps'] as int?,
      duration: milliseconds == null
          ? null
          : Duration(milliseconds: milliseconds),
      unitRemaining: json['unitRemaining'] as int?,
    );
  }

  Map<String, Object?> toJson() => {
    'weightKilograms': weight?.kilograms,
    'reps': reps,
    'durationMilliseconds': duration?.inMilliseconds,
    'unitRemaining': unitRemaining,
  };

  SetLogInput withReps(int? reps) => SetLogInput(
    weight: weight,
    reps: reps,
    duration: duration,
    unitRemaining: unitRemaining,
  );

  SetLogInput withWeight(Weight? weight) => SetLogInput(
    weight: weight,
    reps: reps,
    duration: duration,
    unitRemaining: unitRemaining,
  );

  SetLogInput withDuration(Duration? duration) => SetLogInput(
    weight: weight,
    reps: reps,
    duration: duration,
    unitRemaining: unitRemaining,
  );
}

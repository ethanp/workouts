import 'package:collection/collection.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/muscle_group.dart';

/// Working sets one exercise added to a muscle group.
class const ExerciseSetCount({
  required final String exerciseName,
  required final int sets,
});

class const MuscleGroupWork({
  required final MuscleGroup muscleGroup,

  /// Most sets first, never empty.
  required final List<ExerciseSetCount> exercises,
}) {
  int get sets => exercises.fold(0, (total, exercise) => total + exercise.sets);
}

/// Where the logged working sets of the last 4 weeks landed. A side of a
/// one-sided exercise is its own set.
class const MuscleWork({
  /// Most sets first. Groups without a set are left out.
  required final List<MuscleGroupWork> groups,

  /// Sets of exercises nobody has given a muscle group yet.
  required final int unclassifiedSets,
}) {
  factory fromHistory(TrainingHistory history) {
    final countsByGroup = <MuscleGroup, List<ExerciseSetCount>>{};
    var unclassifiedSets = 0;
    for (final performances in history.performancesByExercise.values) {
      final sets = performances
          .where(
            (performance) => history.isInLastFourWeeks(performance.performedAt),
          )
          .fold(
            0,
            (total, performance) => total + performance.workingSets.length,
          );
      if (sets == 0) continue;
      final exercise = performances.last.exercise;
      switch (exercise.muscleGroup) {
        case null:
          unclassifiedSets += sets;
        // Cardio and breathing have no place on a body.
        case MuscleGroup.other:
          break;
        case final muscleGroup:
          countsByGroup
              .putIfAbsent(muscleGroup, () => [])
              .add(ExerciseSetCount(exerciseName: exercise.name, sets: sets));
      }
    }
    return MuscleWork(
      groups: [
        for (final MapEntry(key: muscleGroup, value: counts)
            in countsByGroup.entries)
          MuscleGroupWork(
            muscleGroup: muscleGroup,
            exercises: counts.sortedBy<num>((count) => -count.sets),
          ),
      ].sortedBy<num>((work) => -work.sets),
      unclassifiedSets: unclassifiedSets,
    );
  }

  /// The count of the busiest group; 0 without any.
  int get mostSets => groups.firstOrNull?.sets ?? 0;
}

import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_exercise.dart';

/// What the rest before the next set is for, in one short line.
class const RestPurpose(
  final ExerciseSetPlanContext _plan, {

  /// What the next set is about to be logged with, which follows the last log
  /// and the user's edits rather than the plan. Null when it counts no reps.
  required final int? nextSetReps,
}) {
  /// Below this, rest is a breather rather than time for muscles to recover.
  static const _recoveryRest = Duration(minutes: 1);

  static const _numberWords = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', //
    'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
  ];

  String get sentence {
    if (_plan.currentSideOfPair > 1) {
      return 'A moment to switch sides and settle in.';
    }
    final WorkoutExercise exercise = _plan.exercise;
    if (exercise.trainingKind == TrainingKind.chiGongMobility) {
      return 'A breath, then the same easy range.';
    }
    if (exercise.trainingKind == TrainingKind.pilatesBall) {
      return 'A few breaths, then the same smooth control.';
    }
    if (_plan.restDuration < _recoveryRest) {
      return 'A short breather that keeps you warm.';
    }
    return 'Gives your $_musclesWorked time for $_nextEffort.';
  }

  String get _musclesWorked => switch (_plan.exercise.muscleGroup) {
    MuscleGroup.arms => 'arms',
    MuscleGroup.back => 'back',
    MuscleGroup.calvesAndFeet => 'calves',
    MuscleGroup.chest => 'chest',
    MuscleGroup.core => 'core',
    MuscleGroup.legs => 'legs',
    MuscleGroup.neck => 'neck',
    MuscleGroup.shoulders => 'shoulders',
    MuscleGroup.other || null => 'body',
  };

  String get _nextEffort {
    final int? reps = nextSetReps;
    if (reps == null || reps < 1) return 'another steady set';
    final String count = reps < _numberWords.length
        ? _numberWords[reps]
        : '$reps';
    return '$count more steady ${reps == 1 ? 'rep' : 'reps'}';
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/next_set_drafts.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

ExerciseSetPlanContext _plan(Sidedness sidedness, {required int logged}) {
  final exercise = WorkoutExercise(
    id: 'row',
    name: 'Kettlebell row',
    modality: ExerciseModality.reps,
    prescription: '',
    setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
    sidedness: sidedness,
    targetSets: 2,
  );
  return ExerciseSetPlanContext(
    exercise: exercise,
    block: SessionBlock(
      id: 'block',
      sessionId: 'session',
      type: WorkoutBlockType.strength,
      blockIndex: 0,
      targetDuration: const Duration(minutes: 5),
      exercises: [exercise],
      logs: [
        for (var setIndex = 0; setIndex < logged; setIndex++)
          SessionSetLog(
            id: '$setIndex',
            sessionBlockId: 'block',
            exerciseId: 'row',
            setIndex: setIndex,
            weight: const Weight.kilograms(16),
            reps: 8,
          ),
      ],
    ),
  );
}

/// What logging the next set saves when something else was dialed in for it.
SetLogInput _saved(ExerciseSetPlanContext plan) => const NextSetDrafts()
    .withDraft(plan, const SetLogInput(weight: Weight.kilograms(24), reps: 5))
    .nextSetInput(plan);

void main() {
  test('a second side saves what the first did, whatever was dialed in', () {
    for (final logged in [1, 3]) {
      final saved = _saved(_plan(Sidedness.oneSideAtATime, logged: logged));
      expect(saved.reps, 8);
      expect(saved.weight, const Weight.kilograms(16));
    }
  });

  test('a first side, and a set worked together, save what was dialed in', () {
    expect(_saved(_plan(Sidedness.oneSideAtATime, logged: 2)).reps, 5);
    expect(_saved(_plan(Sidedness.together, logged: 1)).reps, 5);
  });
}

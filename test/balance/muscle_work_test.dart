import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/muscle_work.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

import '../support/made_up_people.dart';

void main() {
  WorkoutExercise exercise(String name, MuscleGroup? muscleGroup) =>
      MadeUpPerson.weightedExercise(
        name: name,
        weight: Weight.pounds(50),
      ).copyWith(muscleGroup: muscleGroup);

  test('counts logged sets of the last 4 weeks by muscle group', () {
    final work = MuscleWork.fromHistory(
      MadeUpPerson(
        sessions: [
          MadeUpPerson.session(
            daysAgo: 27,
            exercises: [
              exercise('Row', MuscleGroup.back),
              exercise('Squat', MuscleGroup.legs),
              exercise('Mystery', null),
              exercise('Box breathing', MuscleGroup.other),
            ],
          ),
          MadeUpPerson.session(
            daysAgo: 1,
            exercises: [exercise('Pulldown', MuscleGroup.back)],
            loggedSets: 2,
          ),
          MadeUpPerson.session(
            daysAgo: 28,
            exercises: [exercise('Press', MuscleGroup.chest)],
          ),
        ],
      ).history,
    );

    expect(work.groups.map((group) => group.muscleGroup), [
      MuscleGroup.back,
      MuscleGroup.legs,
    ]);
    expect(work.groups.first.sets, 5);
    expect(work.groups.first.exercises.map((count) => count.exerciseName), [
      'Row',
      'Pulldown',
    ]);
    expect(work.unclassifiedSets, 3);
    expect(work.mostSets, 5);
  });
}

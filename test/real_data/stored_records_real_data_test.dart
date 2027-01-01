import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';
import 'package:workouts/services/repositories/goals_repository_powersync.dart';
import 'package:workouts/services/repositories/session/session_hydrator.dart';

void main() {
  final RealDataSnapshot snapshot = RealDataSnapshot.ofPackageUnderTest();
  final String? skipReason = snapshot.skipReasonUntilExported;
  late TrainingHistory history;
  late List<String> storedMuscleGroups;

  setUpAll(() async {
    if (skipReason != null) return;
    final database = await snapshot.openWith(schema);
    final sessions = await SessionHydrator(database).fetchSessions();
    history = TrainingHistory(
      sessions: sessions,
      cardioWorkouts: await CardioRepositoryPowerSync(database)
          .watchCardioWorkouts()
          .first,
      goals: await GoalsRepositoryPowerSync(database).fetchGoals(),
      now: clock.now(),
      checkIns: await BodyCheckInsRepository(database).watchAll().first,
      observations: await FreedomRepository(database).watchAll().first,
    );
    storedMuscleGroups = [
      for (final row in await database.getAll(
        'SELECT DISTINCT muscle_group FROM exercises '
        'WHERE muscle_group IS NOT NULL',
      ))
        row['muscle_group'] as String,
    ];
    await database.close();
  });

  test('every logged gym session counts toward a kind', () {
    final lastGym = history.mix.of(TrainingKind.gymStrength);
    expect(lastGym.lastTrained, isNotNull);
  }, skip: skipReason);

  test('the recorded walking and running days follow the local calendar', () {
    final days = history.freedom.days;
    expect(
      days.map((day) => history.daysAgo(day.date)).toSet(),
      hasLength(days.length),
    );
    expect(
      days.every((day) => day.seconds > 0 && history.daysAgo(day.date) < 56),
      isTrue,
    );
    expect(history.freedom.summary, isNotEmpty);
  }, skip: skipReason);

  test('there is a run to suggest or a reason against one', () {
    final RunPlan runPlan = RunPlan.byFixedRules(history, const SymptomLog());
    printOnFailure(runPlan.coachNote);
    expect(runPlan.reason, endsWith('.'));
    if (runPlan case WalkJogToday(:final walkJog)) {
      final longestInFourWeeks = history.cardioWorkouts
          .where(
            (workout) =>
                Outing.of(workout) == Outing.run &&
                history.daysAgo(workout.startedAt) < 28,
          )
          .map((run) => run.durationSeconds)
          .fold(0, math.max);
      if (longestInFourWeeks == 0) expect(walkJog, WalkJog.steps.first);
    }
  }, skip: skipReason);

  test('each answer reads as a sentence', () {
    for (final answer in history.answers) {
      // Printed for whoever runs this by hand; the rows stay on this machine.
      printOnFailure('${answer.title}: ${answer.verdict} ${answer.sentence}');
      expect(answer.sentence, endsWith('.'));
    }
  }, skip: skipReason);

  test('every stored muscle group is one the app knows', () {
    expect(storedMuscleGroups, isNotEmpty);
    for (final name in storedMuscleGroups) {
      expect(MuscleGroup.fromName(name), isNotNull, reason: name);
    }
  }, skip: skipReason);
}

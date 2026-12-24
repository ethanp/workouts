import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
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
      now: DateTime.now(),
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

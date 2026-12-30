import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/session/session_exercise_store.dart';
import 'package:workouts/services/repositories/session/session_hydrator.dart';
import 'package:workouts/services/repositories/session/session_set_log_store.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late SessionHydrator hydrator;
  late SessionExerciseStore store;

  const extension = WorkoutExercise(
    id: 'extension',
    name: 'Made-up Extension',
    modality: ExerciseModality.reps,
    prescription: '',
  );
  const hang = WorkoutExercise(
    id: 'hang',
    name: 'Made-up Hang',
    modality: ExerciseModality.hold,
    prescription: '',
    setMetricsStyle: ExerciseSetMetricsStyle.durationOnly,
  );

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('swap_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    hydrator = SessionHydrator(database);
    store = SessionExerciseStore(
      database,
      hydrator,
      SessionSetLogStore(database),
    );
    await database.execute(
      "INSERT INTO sessions (id, template_id, started_at) "
      "VALUES ('session', 'template', '2026-06-01T10:00:00Z')",
    );
    await database.execute(
      'INSERT INTO session_blocks (id, session_id, block_index, type, '
      'target_duration_seconds) '
      "VALUES ('block', 'session', 0, 'strength', 600)",
    );
    await database.execute(
      "INSERT INTO exercises (id, name, modality, set_metrics_style) "
      "VALUES ('extension', 'Made-up Extension', 'reps', 'repsOnly'), "
      "('hang', 'Made-up Hang', 'hold', 'durationOnly')",
    );
    await database.execute(
      'INSERT INTO session_block_exercises (id, block_id, exercise_id, '
      'exercise_index, prescription, planned_sets, rest_duration_seconds) '
      "VALUES ('row', 'block', 'extension', 0, '3 sets', ?, 90)",
      [
        PlannedSet.listToJsonString(
          List.filled(3, PlannedSet(reps: 8, weight: Weight.pounds(33))),
        ),
      ],
    );
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<WorkoutExercise> swapTo(WorkoutExercise picked) async {
    final Session before = await hydrator.fetchSessionById('session');
    final Session after = await store.replaceExercise(
      before,
      'block',
      extension.id,
      picked,
    );
    return after.blocks.single.exercises.single;
  }

  test('a hold swapped in for weighted reps is timed only', () async {
    final swapped = await swapTo(hang);

    expect(swapped.name, hang.name);
    expect(swapped.setMetricsStyle, ExerciseSetMetricsStyle.durationOnly);
    expect(swapped.plannedSets.map((set) => set.reps), everyElement(isNull));
    expect(swapped.plannedSets.map((set) => set.weight), everyElement(isNull));
    expect(swapped.plannedSets.map((set) => set.duration?.inSeconds), [30, 30]);
    expect(swapped.restDuration, const Duration(seconds: 60));
  });

  test('the exercise swapped in brings the plan it had last time', () async {
    await database.execute(
      "INSERT INTO sessions (id, started_at) "
      "VALUES ('earlier', '2026-05-01T10:00:00Z')",
    );
    await database.execute(
      "INSERT INTO session_blocks (id, session_id) "
      "VALUES ('earlier-block', 'earlier')",
    );
    await database.execute(
      'INSERT INTO session_block_exercises (id, block_id, exercise_id, '
      'exercise_index, prescription, planned_sets, work_duration_seconds) '
      "VALUES ('earlier-row', 'earlier-block', 'hang', 0, '3 x 20s', ?, 20)",
      [
        PlannedSet.listToJsonString(
          List.filled(3, const PlannedSet(duration: Duration(seconds: 20))),
        ),
      ],
    );

    final swapped = await swapTo(hang);

    expect(swapped.prescription, '3 x 20s');
    expect(swapped.plannedSets.map((set) => set.duration?.inSeconds), [
      20,
      20,
      20,
    ]);
    expect(swapped.workDuration, const Duration(seconds: 20));
    expect(swapped.restDuration, isNull);
  });
}

import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('usual_sets_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  const press = WorkoutExercise(
    id: 'press',
    name: 'Made-up Press',
    modality: ExerciseModality.reps,
    prescription: '',
    setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
  );

  Future<WorkoutExercise> usual([WorkoutExercise exercise = press]) =>
      LibraryExerciseStore(database).withUsualSets(exercise);

  Future<void> planIn(
    String table, {
    required String blockId,
    required int reps,
  }) => database.execute(
    'INSERT INTO $table (id, block_id, exercise_id, exercise_index, '
    'prescription, planned_sets, rest_duration_seconds) '
    "VALUES (?, ?, 'press', 0, '3 sets', ?, 90)",
    [
      '$blockId-press',
      blockId,
      PlannedSet.listToJsonString(
        List.filled(3, PlannedSet(reps: reps, weight: Weight.pounds(40))),
      ),
    ],
  );

  Future<void> inSession(DateTime startedAt, {required int reps}) async {
    final id = startedAt.toIso8601String();
    await database.execute(
      'INSERT INTO sessions (id, started_at) VALUES (?, ?)',
      [id, id],
    );
    await database.execute(
      'INSERT INTO session_blocks (id, session_id) VALUES (?, ?)',
      ['$id-block', id],
    );
    await planIn('session_block_exercises', blockId: '$id-block', reps: reps);
  }

  Future<void> inTemplate({required int reps}) async {
    await database.execute(
      'INSERT INTO workout_templates (id, updated_at) VALUES (?, ?)',
      ['template', DateTime.utc(2026, 6, 20).toIso8601String()],
    );
    await database.execute(
      'INSERT INTO workout_blocks (id, template_id) VALUES (?, ?)',
      ['template-block', 'template'],
    );
    await planIn(
      'workout_block_exercises',
      blockId: 'template-block',
      reps: reps,
    );
  }

  test('the latest session decides, before any template', () async {
    await inTemplate(reps: 12);
    await inSession(DateTime.utc(2026, 6, 10), reps: 6);
    await inSession(DateTime.utc(2026, 6, 3), reps: 10);

    final planned = await usual();

    expect(planned.plannedSets, hasLength(3));
    expect(planned.targetSets, 3);
    expect(planned.plannedSets.first.reps, 6);
    expect(planned.plannedSets.first.weight!.pounds, closeTo(40, 0.01));
    expect(planned.restDuration, const Duration(seconds: 90));
  });

  test('a borrowed load lands on a weight the equipment has', () async {
    await inSession(DateTime.utc(2026, 6, 10), reps: 6);
    const stack = EquipmentWeights(step: WeightStep(5, WeightUnit.kilograms));

    final planned = await usual(press.copyWith(equipmentWeights: stack));

    expect(planned.plannedSets.first.weight!.kilograms, 15);
  });

  test('a template decides when no session held it', () async {
    await inTemplate(reps: 12);

    expect((await usual()).plannedSets.first.reps, 12);
  });

  test('one never planned gets two easy sets in its own measure', () async {
    final reps = await usual();
    expect(reps.plannedSets.map((set) => set.reps), [8, 8]);
    expect(reps.restDuration, const Duration(seconds: 60));

    final hold = await usual(
      press.copyWith(setMetricsStyle: ExerciseSetMetricsStyle.durationOnly),
    );
    expect(hold.plannedSets.map((set) => set.duration?.inSeconds), [30, 30]);
    expect(hold.plannedSets.first.reps, isNull);
  });

  test('sets it already has stay', () async {
    await inSession(DateTime.utc(2026, 6, 10), reps: 6);
    final own = press.copyWith(plannedSets: const [PlannedSet(reps: 3)]);

    expect(await usual(own), own);
  });
}

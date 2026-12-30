import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase library;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('muscle_group_test');
    library = await RealDataSnapshot(emptySnapshot).openWith(schema);
  });
  tearDown(() async {
    await library.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<void> save(
    String name,
    MuscleGroup? muscleGroup, {
    bool preserveExisting = false,
  }) => library.writeTransaction(
    (transaction) => LibraryExerciseStore.saveInTransaction(
      transaction,
      WorkoutExercise(
        id: '',
        name: name,
        modality: ExerciseModality.reps,
        prescription: '',
        muscleGroup: muscleGroup,
      ),
      now: '2026-01-01T00:00:00Z',
      preserveExisting: preserveExisting,
    ),
  );
  Future<MuscleGroup?> storedGroup(String name) async => MuscleGroup.fromName(
    (await library.get('SELECT muscle_group FROM exercises WHERE name = ?', [
          name,
        ]))['muscle_group']
        as String?,
  );

  test('saving without a muscle group keeps the stored one', () async {
    await save('Made-up press', MuscleGroup.chest);
    await save('Made-up press', null);
    expect(await storedGroup('Made-up press'), MuscleGroup.chest);
    await save('Made-up press', MuscleGroup.shoulders);
    expect(await storedGroup('Made-up press'), MuscleGroup.shoulders);
  });

  test('a template fills in a missing group but never changes one', () async {
    await save('Made-up press', null);
    await save('Made-up press', MuscleGroup.chest, preserveExisting: true);
    await save('Made-up press', MuscleGroup.legs, preserveExisting: true);
    expect(await storedGroup('Made-up press'), MuscleGroup.chest);
  });
}

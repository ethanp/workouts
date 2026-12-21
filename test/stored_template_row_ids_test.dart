import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/services/repositories/templates/stored_template_row_ids.dart';

void main() {
  late Directory databaseDirectory;
  late SqliteDatabase database;

  setUp(() async {
    databaseDirectory = await Directory.systemTemp.createTemp('row_ids_test');
    database = SqliteDatabase(path: '${databaseDirectory.path}/test.db');
    await database.execute(
      'CREATE TABLE workout_blocks (id TEXT, template_id TEXT, block_index INTEGER)',
    );
    await database.execute(
      'CREATE TABLE workout_block_exercises '
      '(id TEXT, block_id TEXT, exercise_id TEXT, exercise_index INTEGER)',
    );
    await database.execute(
      "INSERT INTO workout_blocks VALUES ('block-a', 'template-1', 0), "
      "('block-b', 'template-1', 1), ('other-block', 'template-2', 0)",
    );
    await database.execute(
      "INSERT INTO workout_block_exercises VALUES "
      "('row-1', 'block-a', 'squat', 0), ('row-2', 'block-a', 'row', 1), "
      "('row-3', 'other-block', 'squat', 0)",
    );
  });

  tearDown(() async {
    await database.close();
    await databaseDirectory.delete(recursive: true);
  });

  test('a save can reuse the ids its template already has stored', () async {
    final storedRowIds = await database.writeTransaction(
      (transaction) => StoredTemplateRowIds.read(transaction, 'template-1'),
    );
    expect(storedRowIds.blockIdAt(0), 'block-a');
    expect(storedRowIds.blockIdAt(1), 'block-b');
    expect(storedRowIds.blockIdAt(2), isNull);
    expect(
      storedRowIds.blockExerciseIdAt(
        blockId: 'block-a',
        exerciseId: 'row',
        exerciseIndex: 1,
      ),
      'row-2',
    );
  });

  test('another template, or a changed position, has no stored id', () async {
    final storedRowIds = await database.writeTransaction(
      (transaction) => StoredTemplateRowIds.read(transaction, 'template-1'),
    );
    expect(
      storedRowIds.blockExerciseIdAt(
        blockId: 'other-block',
        exerciseId: 'squat',
        exerciseIndex: 0,
      ),
      isNull,
    );
    expect(
      storedRowIds.blockExerciseIdAt(
        blockId: 'block-a',
        exerciseId: 'row',
        exerciseIndex: 0,
      ),
      isNull,
    );
  });
}

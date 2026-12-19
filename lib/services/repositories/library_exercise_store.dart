import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/exercise_benefit.dart';
import 'package:workouts/models/workout_exercise.dart';

class LibraryExerciseStore(final PowerSyncDatabase _powerSync) {
  Future<String> upsert(WorkoutExercise exercise, {String? now}) =>
      _powerSync.writeTransaction(
        (transaction) => saveInTransaction(
          transaction,
          exercise,
          now: now ?? DateTime.now().toIso8601String(),
        ),
      );

  static Future<String> saveInTransaction(
    SqliteWriteContext transaction,
    WorkoutExercise exercise, {
    required String now,
    bool preserveExisting = false,
  }) async {
    final List<Object?> details = [
      exercise.modality.name,
      exercise.equipment ?? '',
      exercise.setMetricsStyle.name,
      jsonEncode(exercise.cues),
      ExerciseBenefit.listToJsonString(exercise.benefits),
      exercise.isUnilateral ? 1 : 0,
      now,
      now,
    ];
    for (var variant = 0; ; variant++) {
      final String name = switch (variant) {
        0 => exercise.name,
        1 => '${exercise.name} (workout variant)',
        _ => '${exercise.name} (workout variant $variant)',
      };
      final row = await transaction.getOptional(
        'SELECT * FROM exercises WHERE name = ?',
        [name],
      );
      if (row == null) {
        await transaction.execute(
          '''
          INSERT INTO exercises (id, name, modality, equipment, set_metrics_style,
            cues, benefits, is_unilateral, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [exercise.id, name, ...details],
        );
        return exercise.id;
      }
      if (preserveExisting) {
        if (_sameExercise(row, exercise)) return row['id'] as String;
        continue;
      }
      final String id = row['id'] as String;
      await transaction.execute(
        '''
        UPDATE exercises SET modality = ?, equipment = ?, set_metrics_style = ?,
          cues = ?, benefits = ?, is_unilateral = ?, created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [...details, id],
      );
      return id;
    }
  }

  static bool _sameExercise(
    Map<String, Object?> row,
    WorkoutExercise exercise,
  ) =>
      row['modality'] == exercise.modality.name &&
      (row['equipment'] ?? '') == (exercise.equipment ?? '') &&
      row['set_metrics_style'] == exercise.setMetricsStyle.name &&
      (row['is_unilateral'] ?? 0) == (exercise.isUnilateral ? 1 : 0) &&
      jsonEncode(stringListFromJsonText(row['cues'] as String?)) ==
          jsonEncode(exercise.cues);
}

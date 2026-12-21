import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/exercise_benefit.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/workout_exercise.dart';

class LibraryExerciseStore(final PowerSyncDatabase _powerSync) {
  Stream<List<String>?> watchCues(String exerciseId) => _powerSync
      .watch(
        'SELECT cues FROM exercises WHERE id = ?',
        parameters: [exerciseId],
      )
      .map(
        (rows) => rows.isEmpty
            ? null
            : stringListFromJsonText(rows.single['cues'] as String?),
      )
      .distinct(const ListEquality<String>().equals);

  Future<bool> applyCueEdit(String exerciseId, ExerciseCueEdit edit) =>
      _powerSync.writeTransaction((transaction) async {
        final row = await transaction.getOptional(
          'SELECT cues FROM exercises WHERE id = ?',
          [exerciseId],
        );
        if (row == null) throw StateError('Exercise no longer exists');
        final updated = edit.applyTo(
          stringListFromJsonText(row['cues'] as String?),
        );
        if (updated == null) return false;
        await transaction.execute(
          'UPDATE exercises SET cues = ?, updated_at = ? WHERE id = ?',
          [
            jsonEncode(updated),
            DateTime.now().toUtc().toIso8601String(),
            exerciseId,
          ],
        );
        return true;
      });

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
        final String newExerciseId = WorkoutExercise.libraryIdFor(name);
        await transaction.execute(
          '''
          INSERT INTO exercises (id, name, modality, equipment, set_metrics_style,
            cues, benefits, is_unilateral, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [newExerciseId, name, ...details],
        );
        return newExerciseId;
      }
      final String id = row['id'] as String;
      if (preserveExisting) {
        if (!_sameExerciseSetup(row, exercise)) continue;
        if (exercise.cues.isNotEmpty &&
            stringListFromJsonText(row['cues'] as String?).isEmpty) {
          await transaction.execute(
            'UPDATE exercises SET cues = ?, updated_at = ? WHERE id = ?',
            [jsonEncode(exercise.cues), now, id],
          );
        }
        return id;
      }
      await transaction.execute(
        '''
        UPDATE exercises SET modality = ?, equipment = ?, set_metrics_style = ?,
          cues = CASE WHEN cues IS NULL OR cues IN ('', '[]') THEN ? ELSE cues END,
          benefits = ?, is_unilateral = ?, created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [...details, id],
      );
      return id;
    }
  }

  static bool _sameExerciseSetup(
    Map<String, Object?> row,
    WorkoutExercise exercise,
  ) =>
      row['modality'] == exercise.modality.name &&
      (row['equipment'] ?? '') == (exercise.equipment ?? '') &&
      row['set_metrics_style'] == exercise.setMetricsStyle.name &&
      (row['is_unilateral'] ?? 0) == (exercise.isUnilateral ? 1 : 0);
}

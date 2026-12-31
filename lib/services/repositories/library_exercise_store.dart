import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/workout_exercise.dart';

/// Writes the library's rows. No cue that states a count is ever stored
/// ([ExerciseCue]): one handed to a save is left out.
class LibraryExerciseStore(final SqliteConnection _powerSync) {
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
        if (updated == null || ExerciseCue.statesCount(edit.cue)) return false;
        await transaction.execute(
          'UPDATE exercises SET cues = ?, updated_at = ? WHERE id = ?',
          [
            jsonEncode(updated),
            clock.now().toUtc().toIso8601String(),
            exerciseId,
          ],
        );
        return true;
      });

  Future<void> setEquipmentWeights(
    String exerciseId,
    EquipmentWeights equipmentWeights,
  ) => _powerSync.execute(
    'UPDATE exercises SET weight_step = ?, weight_unit = ?, updated_at = ? '
    'WHERE id = ?',
    [
      equipmentWeights.step?.label,
      equipmentWeights.shownIn?.label,
      clock.now().toUtc().toIso8601String(),
      exerciseId,
    ],
  );

  /// [exercise] with the sets, reps, weight and rest it had when last planned:
  /// in the latest session holding it, else the latest changed template. Never
  /// planned before, it gets [WorkoutExercise.withFirstSets]. One that already
  /// has sets is returned as it is.
  Future<WorkoutExercise> withUsualSets(WorkoutExercise exercise) async {
    if (exercise.plannedSets.isNotEmpty) return exercise;
    const planColumns =
        'link.planned_sets, link.prescription, link.setup_duration_seconds, '
        'link.work_duration_seconds, link.rest_duration_seconds';
    const hasSets =
        "link.planned_sets IS NOT NULL AND "
        "link.planned_sets NOT IN ('', '[]')";
    final latestPlan = await _powerSync.getOptional(
      '''
      SELECT $planColumns, 0 AS in_template,
        julianday(sessions.started_at) AS planned_at
      FROM session_block_exercises link
      JOIN session_blocks ON session_blocks.id = link.block_id
      JOIN sessions ON sessions.id = session_blocks.session_id
      WHERE link.exercise_id = ? AND $hasSets
      UNION ALL
      SELECT $planColumns, 1, julianday(workout_templates.updated_at)
      FROM workout_block_exercises link
      JOIN workout_blocks ON workout_blocks.id = link.block_id
      JOIN workout_templates ON workout_templates.id = workout_blocks.template_id
      WHERE link.exercise_id = ? AND $hasSets
      ORDER BY in_template, planned_at DESC
      LIMIT 1
      ''',
      [exercise.id, exercise.id],
    );
    if (latestPlan == null) return exercise.withFirstSets();
    Duration? seconds(String column) => switch (latestPlan[column]) {
      final int seconds => Duration(seconds: seconds),
      _ => null,
    };
    final plannedSets = exercise.onEquipment(
      PlannedSet.listFromJsonString(latestPlan['planned_sets'] as String?),
    );
    return exercise.copyWith(
      plannedSets: plannedSets,
      targetSets: plannedSets.length,
      prescription: latestPlan['prescription'] as String? ?? '',
      setupDuration: seconds('setup_duration_seconds'),
      workDuration: seconds('work_duration_seconds'),
      restDuration: seconds('rest_duration_seconds'),
    );
  }

  Future<String> upsert(WorkoutExercise exercise, {String? now}) =>
      _powerSync.writeTransaction(
        (transaction) => saveInTransaction(
          transaction,
          exercise,
          now: now ?? clock.now().toIso8601String(),
        ),
      );

  /// Adds [exercises] as new library rows. Throws [ArgumentError] and adds
  /// none when a name is already taken, ignoring case.
  Future<void> addAll(List<WorkoutExercise> exercises) =>
      _powerSync.writeTransaction((transaction) async {
        final String now = clock.now().toUtc().toIso8601String();
        for (final exercise in exercises) {
          final takenRow = await transaction.getOptional(
            'SELECT name FROM exercises WHERE name = ? COLLATE NOCASE',
            [exercise.name],
          );
          if (takenRow != null) {
            throw ArgumentError('"${takenRow['name']}" already exists');
          }
          await saveInTransaction(transaction, exercise, now: now);
        }
      });

  /// Makes the stored rows match [exercises] by id, clearing what they leave
  /// empty, unlike [upsert]. Throws [ArgumentError]
  /// and changes nothing when a new name belongs to another exercise, ignoring
  /// case.
  Future<void> overwriteDetails(List<WorkoutExercise> exercises) =>
      _powerSync.writeTransaction((transaction) async {
        final String now = clock.now().toUtc().toIso8601String();
        for (final exercise in exercises) {
          final takenRow = await transaction.getOptional(
            'SELECT name FROM exercises '
            'WHERE name = ? COLLATE NOCASE AND id != ?',
            [exercise.name, exercise.id],
          );
          if (takenRow != null) {
            throw ArgumentError('"${takenRow['name']}" already exists');
          }
          await transaction.execute(
            '''
            UPDATE exercises SET name = ?, modality = ?, equipment = ?,
              set_metrics_style = ?, cues = ?, sidedness = ?,
              muscle_group = ?, training_kind = ?, looks_after = ?,
              weight_step = ?, weight_unit = ?, updated_at = ?
            WHERE id = ?
            ''',
            [
              exercise.name,
              exercise.modality.name,
              exercise.equipment ?? '',
              exercise.setMetricsStyle.name,
              jsonEncode(ExerciseCue.withoutCounts(exercise.cues)),
              exercise.sidedness.name,
              exercise.muscleGroup?.name,
              exercise.trainingKind?.name,
              _storedCareAreas(exercise.looksAfter),
              exercise.equipmentWeights.step?.label,
              exercise.equipmentWeights.shownIn?.label,
              now,
              exercise.id,
            ],
          );
        }
      });

  /// Removes the exercises called [names]. Throws [ArgumentError] and removes
  /// none when a name is unknown, or when a template or a session uses one.
  Future<void> deleteUnused(List<String> names) =>
      _powerSync.writeTransaction((transaction) async {
        for (final name in names) {
          final row = await transaction.getOptional(
            '''
            SELECT id,
              id IN (SELECT exercise_id FROM workout_block_exercises)
                AS in_template,
              id IN (SELECT exercise_id FROM session_block_exercises
                UNION SELECT exercise_id FROM session_set_logs
                UNION SELECT exercise_id FROM session_notes) AS in_session
            FROM exercises WHERE name = ?
            ''',
            [name],
          );
          if (row == null) {
            throw ArgumentError('No library exercise is called "$name"');
          }
          if (row['in_session'] == 1) {
            throw ArgumentError('"$name" is part of a recorded session');
          }
          if (row['in_template'] == 1) {
            throw ArgumentError('"$name" is used by a workout template');
          }
          await transaction.execute('DELETE FROM exercises WHERE id = ?', [
            row['id'],
          ]);
        }
      });

  /// Null for no areas, so a save can never overwrite stored ones with none.
  static String? _storedCareAreas(List<CareArea> looksAfter) =>
      looksAfter.isEmpty ? null : CareArea.listToJsonString(looksAfter);

  /// Saves [exercise] under its name and returns the id of its library row.
  /// A null muscle group or training kind, or empty `looksAfter`, means the
  /// caller does not know it, so it never clears a stored one.
  static Future<String> saveInTransaction(
    SqliteWriteContext transaction,
    WorkoutExercise exercise, {
    required String now,
    bool preserveExisting = false,
  }) async {
    final List<String> cues = ExerciseCue.withoutCounts(exercise.cues);
    final List<Object?> details = [
      exercise.modality.name,
      exercise.equipment ?? '',
      exercise.setMetricsStyle.name,
      jsonEncode(cues),
      exercise.sidedness.name,
      exercise.muscleGroup?.name,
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
        final String idFromName = WorkoutExercise.libraryIdFor(name);
        // An exercise renamed away from this name still holds its id.
        final idHolder = await transaction.getOptional(
          'SELECT id FROM exercises WHERE id = ?',
          [idFromName],
        );
        final String newExerciseId = idHolder == null
            ? idFromName
            : const Uuid().v4();
        await transaction.execute(
          '''
          INSERT INTO exercises (id, name, modality, equipment, set_metrics_style,
            cues, sidedness, muscle_group, created_at, updated_at,
            training_kind, looks_after, weight_step, weight_unit)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            newExerciseId,
            name,
            ...details,
            exercise.trainingKind?.name,
            _storedCareAreas(exercise.looksAfter),
            exercise.equipmentWeights.step?.label,
            exercise.equipmentWeights.shownIn?.label,
          ],
        );
        return newExerciseId;
      }
      final String id = row['id'] as String;
      if (preserveExisting) {
        if (!_sameExerciseSetup(row, exercise)) continue;
        if (cues.isNotEmpty &&
            stringListFromJsonText(row['cues'] as String?).isEmpty) {
          await transaction.execute(
            'UPDATE exercises SET cues = ?, updated_at = ? WHERE id = ?',
            [jsonEncode(cues), now, id],
          );
        }
        if (exercise.muscleGroup != null && row['muscle_group'] == null) {
          await transaction.execute(
            'UPDATE exercises SET muscle_group = ?, updated_at = ? WHERE id = ?',
            [exercise.muscleGroup!.name, now, id],
          );
        }
        await _fillUnclassified(transaction, row, exercise, now: now);
        return id;
      }
      await transaction.execute(
        '''
        UPDATE exercises SET modality = ?, equipment = ?, set_metrics_style = ?,
          cues = CASE WHEN cues IS NULL OR cues IN ('', '[]') THEN ? ELSE cues END,
          sidedness = ?,
          muscle_group = COALESCE(?, muscle_group), created_at = ?, updated_at = ?,
          training_kind = COALESCE(?, training_kind),
          looks_after = COALESCE(?, looks_after)
        WHERE id = ?
        ''',
        [
          ...details,
          exercise.trainingKind?.name,
          _storedCareAreas(exercise.looksAfter),
          id,
        ],
      );
      return id;
    }
  }

  /// Gives a kept library row the kind and areas it lacks.
  static Future<void> _fillUnclassified(
    SqliteWriteContext transaction,
    Map<String, Object?> row,
    WorkoutExercise exercise, {
    required String now,
  }) async {
    final String? kind = row['training_kind'] == null
        ? exercise.trainingKind?.name
        : null;
    final String? looksAfter =
        CareArea.listFromJsonString(row['looks_after'] as String?).isEmpty
        ? _storedCareAreas(exercise.looksAfter)
        : null;
    if (kind == null && looksAfter == null) return;
    await transaction.execute(
      '''
      UPDATE exercises SET training_kind = COALESCE(?, training_kind),
        looks_after = COALESCE(?, looks_after), updated_at = ?
      WHERE id = ?
      ''',
      [kind, looksAfter, now, row['id']],
    );
  }

  static bool _sameExerciseSetup(
    Map<String, Object?> row,
    WorkoutExercise exercise,
  ) =>
      row['modality'] == exercise.modality.name &&
      (row['equipment'] ?? '') == (exercise.equipment ?? '') &&
      row['set_metrics_style'] == exercise.setMetricsStyle.name &&
      Sidedness.fromName(row['sidedness'] as String?) == exercise.sidedness;
}

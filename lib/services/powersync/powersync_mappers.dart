import 'dart:convert';

import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/uncounted_stretch.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:ethan_utils/ethan_utils.dart';

/// Parse targetSets from prescription string.
/// Formats: "3 × 8" -> 3, "5 per side" -> 1, "3 × 5 per side" -> 3
int parseTargetSetsFromPrescription(String prescription) {
  // Look for "N ×" pattern at the start
  final match = RegExp(r'^(\d+)\s*×').firstMatch(prescription);
  if (match != null) {
    return int.parse(match.group(1)!);
  }
  // Default to 1 if no × pattern found
  return 1;
}

ExerciseModality _parseModality(String? value) {
  final modalityStr = value ?? '';
  return ExerciseModality.values.firstWhere(
    (exerciseModality) => exerciseModality.name == modalityStr,
    orElse: () => ExerciseModality.reps,
  );
}

ExerciseSetMetricsStyle parseSetMetricsStyle(
  String? value, {
  required ExerciseModality modality,
  required List<PlannedSet> plannedSets,
}) {
  final inferredSetMetricsStyle = inferSetMetricsStyle(
    modality: modality,
    plannedSets: plannedSets,
  );
  final setMetricsStyleValue = value ?? '';
  final storedSetMetricsStyle = ExerciseSetMetricsStyle.values.firstWhere(
    (setMetricsStyle) => setMetricsStyle.name == setMetricsStyleValue,
    orElse: () => inferredSetMetricsStyle,
  );
  if (inferredSetMetricsStyle == ExerciseSetMetricsStyle.repsAndWeight) {
    return inferredSetMetricsStyle;
  }
  if (inferredSetMetricsStyle == ExerciseSetMetricsStyle.durationOnly) {
    return inferredSetMetricsStyle;
  }
  if (inferredSetMetricsStyle == ExerciseSetMetricsStyle.repsAndDuration &&
      storedSetMetricsStyle != ExerciseSetMetricsStyle.repsAndWeight) {
    return inferredSetMetricsStyle;
  }
  return storedSetMetricsStyle;
}

Duration? _durationFromSeconds(Object? raw) {
  if (raw == null) return null;
  return Duration(seconds: raw as int);
}

DateTime _localDateTimeFromRow(Object? raw) {
  if (raw is! String) throw const FormatException('timestamp must be text');
  return DateTime.parse(raw).toLocal();
}

DateTime? _nullableLocalDateTimeFromRow(Object? raw) {
  if (raw == null) return null;
  return _localDateTimeFromRow(raw);
}

String _prefixed(String prefix, String name) {
  return prefix.isEmpty ? name : '${prefix}_$name';
}

WorkoutExercise _exerciseFromJoinRow({
  required Map<String, dynamic> row,
  required String exercisePrefix,
  required String linkPrefix,
}) {
  final prescription = row[_prefixed(linkPrefix, 'prescription')] as String;
  final storedPlannedSets = PlannedSet.listFromJsonString(
    row[_prefixed(linkPrefix, 'planned_sets')] as String?,
  );
  final modality = _parseModality(
    row[_prefixed(exercisePrefix, 'modality')] as String?,
  );
  final targetSets = storedPlannedSets.isNotEmpty
      ? storedPlannedSets.length
      : parseTargetSetsFromPrescription(prescription);
  final plannedSets = storedPlannedSets.isNotEmpty
      ? storedPlannedSets
      : PlannedSet.fromLegacyPrescription(
          modality: modality,
          prescription: prescription,
          targetSets: targetSets,
        );
  return WorkoutExercise(
    id: row[_prefixed(exercisePrefix, 'id')] as String,
    name: row[_prefixed(exercisePrefix, 'name')] as String,
    modality: modality,
    prescription: prescription,
    targetSets: targetSets,
    equipment: row[_prefixed(exercisePrefix, 'equipment')] as String?,
    setMetricsStyle: parseSetMetricsStyle(
      row[_prefixed(exercisePrefix, 'set_metrics_style')] as String?,
      modality: modality,
      plannedSets: plannedSets,
    ),
    cues: stringListFromJsonText(
      row[_prefixed(exercisePrefix, 'cues')] as String?,
    ),
    isUnilateral: _boolFromInt(row[_prefixed(exercisePrefix, 'is_unilateral')]),
    muscleGroup: MuscleGroup.fromName(
      row[_prefixed(exercisePrefix, 'muscle_group')] as String?,
    ),
    equipmentWeights: EquipmentWeights.stored(
      step: row[_prefixed(exercisePrefix, 'weight_step')] as String?,
      unit: row[_prefixed(exercisePrefix, 'weight_unit')] as String?,
    ),
    setupDuration: _durationFromSeconds(
      row[_prefixed(linkPrefix, 'setup_duration_seconds')],
    ),
    workDuration: _durationFromSeconds(
      row[_prefixed(linkPrefix, 'work_duration_seconds')],
    ),
    restDuration: _durationFromSeconds(
      row[_prefixed(linkPrefix, 'rest_duration_seconds')],
    ),
    plannedSets: plannedSets,
    trainingKind: TrainingKind.fromName(
      row[_prefixed(exercisePrefix, 'training_kind')] as String?,
    ),
    looksAfter: CareArea.listFromJsonString(
      row[_prefixed(exercisePrefix, 'looks_after')] as String?,
    ),
  );
}

bool _boolFromInt(Object? value) {
  if (value is int) return value != 0;
  if (value is bool) return value;
  return false;
}

/// Map normalized exercise row to WorkoutExercise model.
WorkoutExercise exerciseFromRow(Map<String, dynamic> row) {
  return _exerciseFromJoinRow(row: row, exercisePrefix: '', linkPrefix: '');
}

/// Map normalized workout_block_exercises row to WorkoutExercise.
/// This includes exercise data joined with block-specific prescription/durations.
WorkoutExercise workoutExerciseFromJoinRow(Map<String, dynamic> row) {
  return _exerciseFromJoinRow(row: row, exercisePrefix: 'e', linkPrefix: 'wbe');
}

/// Map normalized session_block_exercises row to WorkoutExercise.
WorkoutExercise sessionExerciseFromJoinRow(Map<String, dynamic> row) {
  return _exerciseFromJoinRow(row: row, exercisePrefix: 'e', linkPrefix: 'sbe');
}

/// Map normalized workout_blocks row to WorkoutBlock model.
WorkoutBlock workoutBlockFromRow(
  Map<String, dynamic> blockRow,
  List<WorkoutExercise> exercises,
) {
  return WorkoutBlock(
    id: blockRow['id'] as String,
    type: WorkoutBlockType.values.firstWhere(
      (workoutBlockType) =>
          workoutBlockType.name == (blockRow['type'] as String),
      orElse: () => WorkoutBlockType.strength,
    ),
    title: blockRow['title'] as String,
    targetDuration: Duration(
      seconds: blockRow['target_duration_seconds'] as int,
    ),
    exercises: exercises,
    description: blockRow.stringOrEmpty('description'),
    rounds: blockRow['rounds'] as int? ?? 1,
  );
}

/// Map normalized workout_templates row to WorkoutTemplate model.
WorkoutTemplate workoutTemplateFromRow(
  Map<String, dynamic> templateRow,
  List<WorkoutBlock> blocks,
) {
  return WorkoutTemplate(
    id: templateRow['id'] as String,
    name: templateRow['name'] as String,
    goal: templateRow['goal'] as String,
    blocks: blocks,
    createdAt: templateRow['created_at'] != null
        ? DateTime.parse(templateRow['created_at'] as String)
        : null,
    updatedAt: templateRow['updated_at'] != null
        ? DateTime.parse(templateRow['updated_at'] as String)
        : null,
    notes: templateRow['notes'] as String?,
    request: templateRow['request'] as String?,
  );
}

/// Map normalized session_set_logs row to SessionSetLog model.
SessionSetLog sessionSetLogFromRow(Map<String, dynamic> row) {
  return SessionSetLog(
    id: row['id'] as String,
    sessionBlockId: row['block_id'] as String,
    exerciseId: row['exercise_id'] as String,
    setIndex: row['set_index'] as int,
    weight: _weightFromKg(row['weight_kg']),
    reps: row['reps'] as int?,
    duration: _durationFromSeconds(row['duration_seconds']),
    unitRemaining: row['unit_remaining'] as int?,
    loggedAt: row['logged_at'] == null
        ? null
        : DateTime.parse(row['logged_at'] as String),
  );
}

Weight? _weightFromKg(Object? weightKg) {
  if (weightKg is! num) return null;
  return Weight.kilograms(weightKg.toDouble());
}

/// Map normalized session_blocks row to SessionBlock model.
SessionBlock sessionBlockFromRow(
  Map<String, dynamic> blockRow,
  List<WorkoutExercise> exercises,
  List<SessionSetLog> logs,
) {
  return SessionBlock(
    id: blockRow['id'] as String,
    sessionId: blockRow['session_id'] as String,
    type: WorkoutBlockType.values.firstWhere(
      (workoutBlockType) =>
          workoutBlockType.name == (blockRow['type'] as String),
      orElse: () => WorkoutBlockType.strength,
    ),
    blockIndex: blockRow['block_index'] as int,
    exercises: exercises,
    logs: logs,
    targetDuration: Duration(
      seconds: blockRow['target_duration_seconds'] as int,
    ),
    actualDuration: _durationFromSeconds(blockRow['actual_duration_seconds']),
    notes: blockRow['notes'] as String?,
    roundIndex: blockRow['round_index'] as int?,
    totalRounds: blockRow['total_rounds'] as int?,
  );
}

/// Reads `sessions.uncounted_stretches`, a JSON array; NULL holds none.
List<UncountedStretch> uncountedStretchesFromColumn(Object? column) => [
  if (column is String)
    for (final stretch in jsonDecode(column) as List<dynamic>)
      UncountedStretch.fromJson(stretch as Map<String, dynamic>),
];

/// Map normalized sessions row to Session model.
Session sessionFromRow(
  Map<String, dynamic> sessionRow,
  List<SessionBlock> blocks,
) {
  final DateTime? pausedAt = _nullableLocalDateTimeFromRow(
    sessionRow['paused_at'],
  );
  return Session(
    id: sessionRow['id'] as String,
    templateId: sessionRow['template_id'] as String,
    startedAt: _localDateTimeFromRow(sessionRow['started_at']),
    completedAt: _nullableLocalDateTimeFromRow(sessionRow['completed_at']),
    duration: sessionRow['duration_seconds'] != null
        ? Duration(seconds: sessionRow['duration_seconds'] as int)
        : null,
    notes: sessionRow['notes'] as String?,
    averageHeartRate: sessionRow['average_heart_rate'] as int?,
    maxHeartRate: sessionRow['max_heart_rate'] as int?,
    blocks: blocks,
    isPaused: pausedAt != null,
    pausedAt: pausedAt,
    totalPausedDuration: Duration(
      seconds: sessionRow['total_paused_duration_seconds'] as int? ?? 0,
    ),
    uncountedStretches: uncountedStretchesFromColumn(
      sessionRow['uncounted_stretches'],
    ),
    updatedAt: _nullableLocalDateTimeFromRow(sessionRow['updated_at']),
  );
}

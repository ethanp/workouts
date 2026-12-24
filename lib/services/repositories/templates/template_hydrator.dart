import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/powersync/powersync_mappers.dart' as mappers;

class TemplateHydrator(final SqliteConnection _powerSync) {
  Future<List<String>> fetchExerciseNames() async {
    final exerciseNameRows = await _powerSync.getAll(
      'SELECT DISTINCT name FROM exercises ORDER BY name',
    );
    return exerciseNameRows.mapL(
      (exerciseNameRow) => exerciseNameRow['name'] as String,
    );
  }

  Future<List<WorkoutExercise>> fetchExercises() async {
    final exerciseRows = await _powerSync.getAll(
      'SELECT * FROM exercises ORDER BY name',
    );
    final exercises = exerciseRows.mapL((exerciseRow) {
      final modality = ExerciseModality.values.firstWhere(
        (exerciseModality) =>
            exerciseModality.name == exerciseRow['modality'] as String?,
        orElse: () => ExerciseModality.reps,
      );
      return WorkoutExercise(
        id: exerciseRow['id'] as String,
        name: exerciseRow['name'] as String,
        modality: modality,
        prescription: '',
        equipment: exerciseRow['equipment'] as String?,
        setMetricsStyle: mappers.parseSetMetricsStyle(
          exerciseRow['set_metrics_style'] as String?,
          modality: modality,
          plannedSets: const [],
        ),
        cues: stringListFromJsonText(exerciseRow['cues'] as String?),
        isUnilateral: (exerciseRow['is_unilateral'] as int? ?? 0) != 0,
        trainingKind: TrainingKind.fromName(
          exerciseRow['training_kind'] as String?,
        ),
        looksAfter: CareArea.listFromJsonString(
          exerciseRow['looks_after'] as String?,
        ),
        muscleGroup: MuscleGroup.fromName(
          exerciseRow['muscle_group'] as String?,
        ),
        equipmentWeights: EquipmentWeights.stored(
          step: exerciseRow['weight_step'] as String?,
          unit: exerciseRow['weight_unit'] as String?,
        ),
      );
    });
    return exercises;
  }

  Future<List<WorkoutTemplate>> hydrateTemplates(
    List<Map<String, dynamic>> templateRows,
  ) async {
    final templates = <WorkoutTemplate>[];
    for (final templateRow in templateRows) {
      final templateId = templateRow['id'] as String;
      final blocks = await hydrateBlocks(templateId);
      templates.add(mappers.workoutTemplateFromRow(templateRow, blocks));
    }
    return templates;
  }

  Future<List<WorkoutBlock>> hydrateBlocks(String templateId) async {
    final blockRows = await _powerSync.getAll(
      'SELECT * FROM workout_blocks WHERE template_id = ? ORDER BY block_index',
      [templateId],
    );
    final blocks = <WorkoutBlock>[];
    for (final blockRow in blockRows) {
      final blockId = blockRow['id'] as String;
      final exercises = await hydrateExercises(blockId);
      blocks.add(mappers.workoutBlockFromRow(blockRow, exercises));
    }
    return blocks;
  }

  Future<List<WorkoutExercise>> hydrateExercises(String blockId) async {
    final exerciseRows = await _powerSync.getAll(
      '''
      SELECT
        e.id as e_id,
        e.name as e_name,
        e.modality as e_modality,
        e.equipment as e_equipment,
        e.set_metrics_style as e_set_metrics_style,
        e.cues as e_cues,
        e.is_unilateral as e_is_unilateral,
        e.training_kind as e_training_kind,
        e.looks_after as e_looks_after,
        e.muscle_group as e_muscle_group,
        e.weight_step as e_weight_step,
        e.weight_unit as e_weight_unit,
        wbe.prescription as wbe_prescription,
        wbe.planned_sets as wbe_planned_sets,
        wbe.setup_duration_seconds as wbe_setup_duration_seconds,
        wbe.work_duration_seconds as wbe_work_duration_seconds,
        wbe.rest_duration_seconds as wbe_rest_duration_seconds
      FROM workout_block_exercises wbe
      INNER JOIN exercises e ON e.id = wbe.exercise_id
      WHERE wbe.block_id = ?
      ORDER BY wbe.exercise_index
      ''',
      [blockId],
    );
    return exerciseRows.mapL(
      (exerciseJoinRow) => mappers.workoutExerciseFromJoinRow(exerciseJoinRow),
    );
  }
}

import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';

class TodayWorkout {
  static const _uuid = Uuid();

  static WorkoutTemplate? decode(String? text, {required String localDate}) {
    if (text == null) return null;
    final draft = jsonDecode(text) as Map<String, dynamic>;
    if (draft['date'] != localDate) return null;
    if (draft['version'] != 1) {
      throw const FormatException('Unsupported workout format');
    }

    final id = draft['id'] as String;
    final workout = draft['workout'] as Map<String, dynamic>;
    final blocks = (workout['blocks'] as List).cast<Map<String, dynamic>>();
    return WorkoutTemplate(
      id: id,
      name: workout['name'] as String,
      goal: workout['goal'] as String? ?? '',
      notes: workout['notes'] as String?,
      blocks: [
        for (final (index, block) in blocks.indexed)
          _block(_uuid.v5(id, 'block:$index'), block),
      ],
    );
  }

  static WorkoutBlock _block(String id, Map<String, dynamic> block) {
    final exercises = (block['exercises'] as List).cast<Map<String, dynamic>>();
    return WorkoutBlock(
      id: id,
      type: WorkoutBlockType.values.byName(block['type'] as String),
      title: block['title'] as String,
      targetDuration: Duration(seconds: block['targetSeconds'] as int),
      exercises: [
        for (final (index, exercise) in exercises.indexed)
          _exercise(_uuid.v5(id, 'exercise:$index'), exercise),
      ],
    );
  }

  static WorkoutExercise _exercise(String id, Map<String, dynamic> exercise) {
    final seconds = exercise['durationSeconds'] as int?;
    final duration = seconds == null ? null : Duration(seconds: seconds);
    final rest = exercise['restSeconds'] as int?;
    final weightKg = exercise['weightKg'] as num?;
    final modality = duration == null
        ? ExerciseModality.reps
        : ExerciseModality.timed;
    final plannedSets = List.filled(
      exercise['sets'] as int? ?? 1,
      PlannedSet(
        reps: exercise['reps'] as int?,
        duration: duration,
        weight: weightKg == null ? null : Weight.kilograms(weightKg.toDouble()),
      ),
    );
    final result = WorkoutExercise(
      id: id,
      name: exercise['name'] as String,
      modality: modality,
      prescription: '',
      equipment: exercise['equipment'] as String?,
      cues: (exercise['cues'] as List?)?.cast<String>() ?? const [],
      workDuration: duration,
      restDuration: rest == null ? null : Duration(seconds: rest),
      targetSets: plannedSets.length,
      plannedSets: plannedSets,
      isUnilateral: exercise['eachSide'] as bool? ?? false,
      setMetricsStyle: inferSetMetricsStyle(
        modality: modality,
        plannedSets: plannedSets,
      ),
    );
    return result.copyWith(prescription: result.prescriptionLabel);
  }
}

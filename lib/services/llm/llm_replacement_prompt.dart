import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/workout_exercise.dart';

class const LlmReplacementPrompt({
  required final String systemPrompt,
  required final String userPrompt,
}) {
  factory forExercise({
    required WorkoutExercise originalExercise,
    String? availableEquipment,
    required List<FitnessGoal> activeGoals,
    required List<WorkoutExercise> libraryExercises,
    Set<String> excludeIds = const {},
  }) {
    final selectableLibrary = libraryExercises.whereL(
      (exercise) =>
          exercise.id != originalExercise.id &&
          !excludeIds.contains(exercise.id),
    );

    final userPrompt = StringBuffer()
      ..writeln('Original exercise to replace:')
      ..writeln(jsonEncode(_originalExerciseJson(originalExercise)))
      ..writeln();
    _writeAvailableEquipment(userPrompt, availableEquipment);
    userPrompt
      ..writeln('Active user goals:')
      ..writeln(jsonEncode(activeGoals.mapL(_goalPromptJson)))
      ..writeln()
      ..writeln(
        'Existing library exercises (prefer these when a good match exists):',
      )
      ..writeln(jsonEncode(selectableLibrary.mapL(_libraryExerciseJson)));

    return LlmReplacementPrompt(
      systemPrompt: _systemPrompt,
      userPrompt: userPrompt.toString(),
    );
  }

  static void _writeAvailableEquipment(
    StringBuffer buffer,
    String? availableEquipment,
  ) {
    if (availableEquipment == null || availableEquipment.trim().isEmpty) {
      return;
    }
    buffer
      ..writeln('Available equipment in current location:')
      ..writeln(availableEquipment)
      ..writeln();
  }

  static Map<String, Object?> _goalPromptJson(FitnessGoal goal) => {
    'id': goal.id,
    'title': goal.title,
    'category': goal.category.name,
    if (goal.description.isNotEmpty) 'description': goal.description,
  };

  static Map<String, Object?> _libraryExerciseJson(WorkoutExercise exercise) =>
      {
        'id': exercise.id,
        'name': exercise.name,
        'modality': exercise.modality.name,
        if (exercise.muscleGroup != null)
          'muscle_group': exercise.muscleGroup!.name,
        if (exercise.equipment != null && exercise.equipment!.isNotEmpty)
          'equipment': exercise.equipment,
        if (exercise.looksAfter.isNotEmpty)
          'looks_after': exercise.looksAfter.mapL((area) => area.name),
      };

  static Map<String, Object?> _originalExerciseJson(
    WorkoutExercise originalExercise,
  ) => {
    'name': originalExercise.name,
    'modality': originalExercise.modality.name,
    if (originalExercise.muscleGroup != null)
      'muscle_group': originalExercise.muscleGroup!.name,
    'prescription': originalExercise.prescription,
    'set_metrics_style': originalExercise.setMetricsStyle.name,
    if (originalExercise.equipment != null &&
        originalExercise.equipment!.isNotEmpty)
      'equipment': originalExercise.equipment,
    if (originalExercise.looksAfter.isNotEmpty)
      'looks_after': originalExercise.looksAfter.mapL((area) => area.name),
    if (originalExercise.cues.isNotEmpty) 'cues': originalExercise.cues,
  };

  static const _systemPrompt =
      '''You are an expert strength and conditioning coach helping a user swap an exercise mid-workout.

The user is in an active session and wants a substitute for one specific exercise — usually because the equipment is taken, an injury flared up, or they want a similar movement with what they have on hand.

Use the original exercise's `muscle_group`, or identify its primary muscle group when that is missing. Every suggestion must train that same muscle group as its primary mover.

For a strength exercise, suggest up to 8 alternatives that cover the standard variations of the movement, skipping the original:
- The compound press, pull, squat or hinge with both a barbell and dumbbells, in each common angle
- The isolation movement for that muscle, on a machine and with dumbbells
For example, replacing a chest press machine: Barbell Bench Press, Dumbbell Bench Press, Incline Barbell Bench Press, Incline Dumbbell Bench Press, Chest Fly Machine, Dumbbell Chest Fly.

For any other exercise (mobility, stretching, breathing, cardio), suggest up to 5 alternatives that serve the same purpose, judged by `looks_after` when it is given.

Every suggestion must also:
- Have cues that follow this: ${ExerciseCue.rule}
- Fit the available equipment when provided
- Stay aligned with the user's active goals

Use an existing library exercise, referenced by its library id, when it is one of these variations. Otherwise propose it as a new exercise. A missing library entry is never a reason to leave a variation out or to substitute a different muscle group.

Respond with valid JSON only, no markdown. Structure:
{
  "suggestions": [
    {
      "library_exercise_id": "<existing library id or null>",
      "reason": "one short sentence on why this is a good substitute",
      "name": "<required when library_exercise_id is null>",
      "modality": "reps|timed|hold|mobility|breath",
      "muscle_group": "arms|back|calvesAndFeet|chest|core|legs|neck|shoulders|other",
      "equipment": "string or null",
      "prescription": "e.g. '3 x 10' or '3 x 30s'",
      "set_metrics_style": "repsOnly|repsAndWeight|durationOnly|repsAndDuration",
      "target_sets": 3,
      "cues": ["short coaching cue", ...]
    }
  ]
}

When `library_exercise_id` is non-null, the other fields can be omitted — the existing row will be used.''';
}

import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';

/// Turns a proposed session into a template. An exercise whose name is in
/// [library] keeps that entry's name and setup and takes only the proposed
/// sets, so saving never adds a near-duplicate beside it.
class const LlmTemplateConverter(final List<WorkoutExercise> library) {
  static const _uuid = Uuid();

  /// Whether two names mean one exercise.
  static bool isSameName(String one, String other) =>
      _loosely(one) == _loosely(other);

  static final _softeners = RegExp(r'\b(gentle|easy|slow|controlled)\b');

  /// The library exercise [name] means: the same name, else the same once
  /// case, hyphens, plurals and words like "gentle" are set aside.
  WorkoutExercise? libraryEntryFor(String name) {
    final exact = name.trim().toLowerCase();
    return library.firstWhereOrNull(
          (entry) => entry.name.toLowerCase() == exact,
        ) ??
        library.firstWhereOrNull(
          (entry) => _loosely(entry.name) == _loosely(name),
        );
  }

  static String _loosely(String name) => name
      .toLowerCase()
      .replaceAll('-', ' ')
      .replaceAll(_softeners, '')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .map(
        (word) => word.length > 3 && word.endsWith('s') && !word.endsWith('ss')
            ? word.substring(0, word.length - 1)
            : word,
      )
      .join(' ');

  static String _titleCased(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');

  WorkoutTemplate fromSession(LlmWorkoutSession session) => WorkoutTemplate(
    id: _uuid.v4(),
    name: session.title,
    goal: session.goal,
    blocks: session.blocks.mapL(_block),
    notes: session.reason,
  );

  WorkoutBlock _block(LlmWorkoutBlock proposed) => WorkoutBlock(
    id: _uuid.v4(),
    title: proposed.title,
    type: WorkoutBlockType.values.firstWhere(
      (type) => type.name == proposed.type,
      orElse: () => WorkoutBlockType.strength,
    ),
    targetDuration: Duration(minutes: proposed.estimatedMinutes),
    exercises: proposed.exercises.mapL(exercise),
    description: proposed.description ?? '',
    rounds: proposed.rounds,
  );

  WorkoutExercise exercise(LlmExercise proposed) {
    final Duration? rest = proposed.restSeconds == null
        ? null
        : Duration(seconds: proposed.restSeconds!);
    final List<String> cues = ExerciseCue.withoutCounts([?proposed.notes]);
    final List<CareArea> looksAfter = [
      for (final area in CareArea.values)
        if (proposed.looksAfter.contains(area.name)) area,
    ];
    final known = libraryEntryFor(proposed.name);

    if (known != null) {
      final plannedSets = proposed.plannedSets.isEmpty
          ? known.plannedSets
          : proposed.plannedSets;
      return known.copyWith(
        id: _uuid.v4(),
        prescription: proposed.prescription,
        plannedSets: plannedSets,
        targetSets: plannedSets.isEmpty ? known.targetSets : plannedSets.length,
        restDuration: rest ?? known.restDuration,
        cues: known.cues.isEmpty ? cues : known.cues,
        muscleGroup: known.muscleGroup ?? proposed.muscleGroup,
        trainingKind: known.trainingKind ?? proposed.trainingKind,
        looksAfter: known.looksAfter.isEmpty ? looksAfter : known.looksAfter,
      );
    }

    return WorkoutExercise(
      id: _uuid.v4(),
      name: _titleCased(proposed.name),
      modality: proposed.modality,
      prescription: proposed.prescription,
      targetSets: proposed.plannedSets.isEmpty
          ? 1
          : proposed.plannedSets.length,
      setMetricsStyle:
          proposed.setMetricsStyle ??
          inferSetMetricsStyle(
            modality: proposed.modality,
            plannedSets: proposed.plannedSets,
          ),
      restDuration: rest,
      cues: cues,
      plannedSets: proposed.plannedSets,
      sidedness: proposed.sidedness,
      muscleGroup: proposed.muscleGroup,
      trainingKind: proposed.trainingKind,
      looksAfter: looksAfter,
    );
  }
}

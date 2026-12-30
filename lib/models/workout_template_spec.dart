import 'package:uuid/uuid.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';

/// The JSON form of a [WorkoutTemplate] that agents read and write through
/// the agent API.
///
/// An exercise prescribes either `reps` or `durationSeconds` per set, repeated
/// `sets` times, and always states `restSeconds`. A template whose sets differ
/// (warmup sets, ramping weight) is written as `plannedSets` instead, which
/// [encode] chooses on its own so that reading a template and writing it back
/// loses nothing.
class WorkoutTemplateSpec {
  static const _uuid = Uuid();

  /// Throws [ArgumentError] naming the offending path when [json] is not a
  /// complete spec. Block ids derive from [templateId] and position, and
  /// exercise ids from the exercise name, so replacing a template with the
  /// same content keeps its ids and a different exercise never takes over
  /// another's.
  static WorkoutTemplate decode(
    Map<String, dynamic> json, {
    required String templateId,
    DateTime? createdAt,
  }) {
    final blocks = _list(json, 'blocks', 'workout');
    return WorkoutTemplate(
      id: templateId,
      name: _text(json, 'name', 'workout'),
      goal: json['goal'] as String? ?? '',
      notes: json['notes'] as String?,
      createdAt: createdAt,
      blocks: [
        for (final (blockIndex, block) in blocks.indexed)
          decodeBlock(
            block,
            blockId: _uuid.v5(
              Namespace.url.value,
              'workouts-template:$templateId/block:$blockIndex',
            ),
            path: 'blocks[$blockIndex]',
          ),
      ],
    );
  }

  static Map<String, dynamic> encode(WorkoutTemplate template) => {
    'name': template.name,
    'goal': template.goal,
    if (template.notes != null && template.notes!.isNotEmpty)
      'notes': template.notes,
    'blocks': [for (final block in template.blocks) _encodeBlock(block)],
  };

  /// One block alone. Throws [ArgumentError] naming the offending place under
  /// [path] when it is not complete.
  static WorkoutBlock decodeBlock(
    Map<String, dynamic> block, {
    required String blockId,
    required String path,
  }) {
    final exercises = _list(block, 'exercises', path);
    final typeName = _text(block, 'type', path);
    final type = WorkoutBlockType.values.asNameMap()[typeName];
    if (type == null) {
      throw ArgumentError(
        '$path.type must be one of '
        '${WorkoutBlockType.values.map((value) => value.name).join(', ')}',
      );
    }
    return WorkoutBlock(
      id: blockId,
      type: type,
      title: _text(block, 'title', path),
      description: block['description'] as String? ?? '',
      rounds: _integer(block, 'rounds', path, minimum: 1) ?? 1,
      targetDuration: Duration(
        seconds: _integer(
          block,
          'targetSeconds',
          path,
          minimum: 1,
          required: true,
        )!,
      ),
      exercises: [
        for (final (exerciseIndex, exercise) in exercises.indexed)
          _decodeExercise(exercise, path: '$path.exercises[$exerciseIndex]'),
      ],
    );
  }

  static WorkoutExercise _decodeExercise(
    Map<String, dynamic> exercise, {
    required String path,
  }) {
    final String name = _text(exercise, 'name', path);
    final plannedSets = _decodePlannedSets(exercise, path);
    final modality = _decodeModality(exercise, plannedSets, path);
    final restSeconds = _integer(
      exercise,
      'restSeconds',
      path,
      minimum: 0,
      required: true,
    )!;
    final setupSeconds = _integer(exercise, 'setupSeconds', path, minimum: 0);
    final workSeconds = plannedSets.first.duration?.inSeconds;
    final unlabeled = WorkoutExercise(
      id: WorkoutExercise.libraryIdFor(name),
      name: name,
      modality: modality,
      prescription: '',
      equipment: exercise['equipment'] as String?,
      cues: ExerciseCue.requireWithoutCounts(
        (exercise['cues'] as List?)?.cast<String>() ?? const [],
        '$path.cues',
      ),
      setupDuration: setupSeconds == null
          ? null
          : Duration(seconds: setupSeconds),
      workDuration: workSeconds == null ? null : Duration(seconds: workSeconds),
      restDuration: Duration(seconds: restSeconds),
      targetSets: plannedSets.length,
      plannedSets: plannedSets,
      sidedness: _decodeSidedness(exercise, path),
      muscleGroup: _decodeMuscleGroup(exercise, path),
      trainingKind: _decodeTrainingKind(exercise, path),
      looksAfter: _decodeLooksAfter(exercise, path),
      setMetricsStyle: inferSetMetricsStyle(
        modality: modality,
        plannedSets: plannedSets,
      ),
    );
    return unlabeled.copyWith(prescription: unlabeled.prescriptionLabel);
  }

  static List<PlannedSet> _decodePlannedSets(
    Map<String, dynamic> exercise,
    String path,
  ) {
    if (exercise.containsKey('plannedSets')) {
      final plannedSets = _list(exercise, 'plannedSets', path);
      return [
        for (final (index, plannedSet) in plannedSets.indexed)
          _decodePlannedSet(plannedSet, '$path.plannedSets[$index]'),
      ];
    }
    final plannedSet = _decodePlannedSet(exercise, path);
    final setCount = _integer(exercise, 'sets', path, minimum: 1) ?? 1;
    return List.filled(setCount, plannedSet);
  }

  static PlannedSet _decodePlannedSet(Map<String, dynamic> set, String path) {
    final reps = _integer(set, 'reps', path, minimum: 1);
    final seconds = _integer(set, 'durationSeconds', path, minimum: 1);
    if ((reps == null) == (seconds == null)) {
      throw ArgumentError(
        '$path requires exactly one of reps and durationSeconds',
      );
    }
    final weightKg = set['weightKg'] as num?;
    if (weightKg != null && reps == null) {
      throw ArgumentError('$path.weightKg requires reps');
    }
    final typeName = set['type'] as String? ?? PlannedSetType.working.name;
    return PlannedSet(
      type:
          PlannedSetType.values.asNameMap()[typeName] ?? PlannedSetType.working,
      reps: reps,
      duration: seconds == null ? null : Duration(seconds: seconds),
      weight: weightKg == null ? null : Weight.kilograms(weightKg.toDouble()),
    );
  }

  static ExerciseModality _decodeModality(
    Map<String, dynamic> exercise,
    List<PlannedSet> plannedSets,
    String path,
  ) {
    final modalityName = exercise['modality'] as String?;
    if (modalityName == null) {
      return plannedSets.first.duration == null
          ? ExerciseModality.reps
          : ExerciseModality.timed;
    }
    final modality = ExerciseModality.values.asNameMap()[modalityName];
    if (modality == null) {
      throw ArgumentError(
        '$path.modality must be one of '
        '${ExerciseModality.values.map((value) => value.name).join(', ')}',
      );
    }
    return modality;
  }

  static Sidedness _decodeSidedness(
    Map<String, dynamic> exercise,
    String path,
  ) {
    final sidednessName = exercise['sidedness'] as String?;
    if (sidednessName == null) return Sidedness.together;
    return Sidedness.values.asNameMap()[sidednessName] ??
        (throw ArgumentError(
          '$path.sidedness must be one of '
          '${Sidedness.values.map((value) => value.name).join(', ')}',
        ));
  }

  static MuscleGroup? _decodeMuscleGroup(
    Map<String, dynamic> exercise,
    String path,
  ) {
    final muscleGroupName = exercise['muscleGroup'] as String?;
    if (muscleGroupName == null) return null;
    final muscleGroup = MuscleGroup.fromName(muscleGroupName);
    if (muscleGroup == null) {
      throw ArgumentError(
        '$path.muscleGroup must be one of '
        '${MuscleGroup.values.map((value) => value.name).join(', ')}',
      );
    }
    return muscleGroup;
  }

  static TrainingKind? _decodeTrainingKind(
    Map<String, dynamic> exercise,
    String path,
  ) {
    final Object? kindName = exercise['trainingKind'];
    if (kindName == null) return null;
    final TrainingKind? kind = TrainingKind.values.asNameMap()[kindName];
    if (kind == null) {
      throw ArgumentError(
        '$path.trainingKind must be one of '
        '${TrainingKind.values.map((value) => value.name).join(', ')}',
      );
    }
    return kind;
  }

  static List<CareArea> _decodeLooksAfter(
    Map<String, dynamic> exercise,
    String path,
  ) {
    final Object? areaNames = exercise['looksAfter'];
    if (areaNames == null) return const [];
    final Map<String, CareArea> areasByName = CareArea.values.asNameMap();
    if (areaNames is! List || !areaNames.every(areasByName.containsKey)) {
      throw ArgumentError(
        '$path.looksAfter must be a list of '
        '${areasByName.keys.join(', ')}',
      );
    }
    return [for (final areaName in areaNames) areasByName[areaName]!];
  }

  static Map<String, dynamic> _encodeBlock(WorkoutBlock block) => {
    'title': block.title,
    'type': block.type.name,
    'targetSeconds': block.targetDuration.inSeconds,
    if (block.description.isNotEmpty) 'description': block.description,
    if (block.rounds != 1) 'rounds': block.rounds,
    'exercises': [
      for (final exercise in block.exercises) encodeExercise(exercise),
    ],
  };

  static Map<String, dynamic> encodeExercise(WorkoutExercise exercise) {
    final plannedSets = exercise.plannedSets;
    final firstSet = plannedSets.isEmpty ? null : plannedSets.first;
    final isUniform =
        firstSet != null &&
        !firstSet.isWarmup &&
        plannedSets.every((plannedSet) => plannedSet == firstSet);
    return {
      'name': exercise.name,
      'modality': exercise.modality.name,
      if (isUniform) ..._encodePlannedSet(firstSet, includeType: false),
      if (isUniform) 'sets': plannedSets.length,
      if (!isUniform)
        'plannedSets': [
          for (final plannedSet in plannedSets)
            _encodePlannedSet(plannedSet, includeType: true),
        ],
      'sidedness': exercise.sidedness.name,
      if (exercise.trainingKind != null)
        'trainingKind': exercise.trainingKind!.name,
      if (exercise.looksAfter.isNotEmpty)
        'looksAfter': [for (final area in exercise.looksAfter) area.name],
      if (exercise.muscleGroup != null)
        'muscleGroup': exercise.muscleGroup!.name,
      'restSeconds': exercise.restDuration?.inSeconds ?? 0,
      if (exercise.setupDuration != null)
        'setupSeconds': exercise.setupDuration!.inSeconds,
      if (exercise.equipment?.isNotEmpty ?? false)
        'equipment': exercise.equipment,
      if (exercise.cues.isNotEmpty) 'cues': exercise.cues,
    };
  }

  static Map<String, dynamic> _encodePlannedSet(
    PlannedSet plannedSet, {
    required bool includeType,
  }) => {
    if (includeType) 'type': plannedSet.type.name,
    if (plannedSet.reps != null) 'reps': plannedSet.reps,
    if (plannedSet.duration != null)
      'durationSeconds': plannedSet.duration!.inSeconds,
    if (plannedSet.weight != null) 'weightKg': plannedSet.weight!.kilograms,
  };

  static List<Map<String, dynamic>> _list(
    Map<String, dynamic> parent,
    String key,
    String path,
  ) {
    final value = parent[key];
    if (value is! List || value.isEmpty) {
      throw ArgumentError('$path.$key must be a non-empty list');
    }
    return value.cast<Map<String, dynamic>>();
  }

  static String _text(Map<String, dynamic> parent, String key, String path) {
    final value = parent[key];
    if (value is! String || value.trim().isEmpty) {
      throw ArgumentError('$path.$key must be nonempty text');
    }
    return value.trim();
  }

  static int? _integer(
    Map<String, dynamic> parent,
    String key,
    String path, {
    required int minimum,
    bool required = false,
  }) {
    final value = parent[key];
    if (value == null) {
      if (required) throw ArgumentError('$path.$key is required');
      return null;
    }
    if (value is! int || value < minimum) {
      throw ArgumentError('$path.$key must be an integer of at least $minimum');
    }
    return value;
  }
}

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The agent API's JSON shape for one library exercise: what is true of the
/// exercise wherever it is used. Sets, load and rest belong to a template
/// ([WorkoutTemplateSpec]).
abstract final class LibraryExerciseSpec() {
  static const _fields = {
    'name',
    'modality',
    'setMetricsStyle',
    'muscleGroup',
    'trainingKind',
    'looksAfter',
    'sidedness',
    'equipment',
    'cues',
    'weightStep',
    'weightUnit',
  };

  /// Throws [ArgumentError] on a missing name or muscle group, an unknown
  /// field, or a value the app does not know.
  static WorkoutExercise decode(Map<String, dynamic> spec) {
    final Object? name = spec['name'];
    if (name is! String || name.trim().isEmpty) {
      throw ArgumentError('Every exercise needs a name');
    }
    final Set<String> unknownFields = spec.keys.toSet().difference(_fields);
    if (unknownFields.isNotEmpty) {
      throw ArgumentError('"$name": unknown ${unknownFields.join(', ')}');
    }
    final MuscleGroup? muscleGroup = _choice(
      spec,
      'muscleGroup',
      MuscleGroup.values,
    );
    if (muscleGroup == null) {
      throw ArgumentError('"$name" needs a muscleGroup');
    }
    final ExerciseModality modality =
        _choice(spec, 'modality', ExerciseModality.values) ??
        ExerciseModality.reps;
    return WorkoutExercise(
      id: WorkoutExercise.libraryIdFor(name.trim()),
      name: name.trim(),
      modality: modality,
      prescription: '',
      setMetricsStyle:
          _choice(spec, 'setMetricsStyle', ExerciseSetMetricsStyle.values) ??
          inferSetMetricsStyle(modality: modality, plannedSets: const []),
      muscleGroup: muscleGroup,
      trainingKind: _choice(spec, 'trainingKind', TrainingKind.values),
      looksAfter: [
        for (final String areaName in _strings(spec, 'looksAfter'))
          _named(areaName, CareArea.values, '"$name" looksAfter'),
      ],
      sidedness:
          _choice(spec, 'sidedness', Sidedness.values) ?? Sidedness.together,
      equipment: _typed<String>(spec, 'equipment'),
      cues: ExerciseCue.requireWithoutCounts(_strings(spec, 'cues'), '"$name"'),
      equipmentWeights: _equipmentWeights(spec),
    );
  }

  static Map<String, dynamic> encode(WorkoutExercise exercise) => {
    'name': exercise.name,
    'modality': exercise.modality.name,
    'setMetricsStyle': exercise.setMetricsStyle.name,
    'muscleGroup': ?exercise.muscleGroup?.name,
    'trainingKind': ?exercise.trainingKind?.name,
    if (exercise.looksAfter.isNotEmpty)
      'looksAfter': exercise.looksAfter.mapL((area) => area.name),
    'sidedness': exercise.sidedness.name,
    if (exercise.equipment?.isNotEmpty ?? false)
      'equipment': exercise.equipment,
    if (exercise.cues.isNotEmpty) 'cues': exercise.cues,
    'weightStep': ?exercise.equipmentWeights.step?.label,
    'weightUnit': ?exercise.equipmentWeights.shownIn?.label,
  };

  /// [exercise] with only the fields in [changes] replaced; a null value
  /// clears a field. A new name keeps the id, so history and templates follow.
  static WorkoutExercise applyChanges(
    WorkoutExercise exercise,
    Map<String, dynamic> changes,
  ) => decode({...encode(exercise), ...changes}).copyWith(id: exercise.id);

  static EquipmentWeights _equipmentWeights(Map<String, dynamic> spec) {
    final String? step = _typed<String>(spec, 'weightStep');
    final String? unit = _typed<String>(spec, 'weightUnit');
    final weights = EquipmentWeights.stored(step: step, unit: unit);
    if (step != null && weights.step == null) {
      throw ArgumentError(
        '"${spec['name']}" weightStep must read like "5 kg" or "10 lb"',
      );
    }
    if (unit != null && weights.shownIn == null) {
      throw ArgumentError('"${spec['name']}" weightUnit must be lb or kg');
    }
    return weights;
  }

  static T? _choice<T extends Enum>(
    Map<String, dynamic> spec,
    String field,
    List<T> choices,
  ) {
    final String? choiceName = _typed<String>(spec, field);
    if (choiceName == null) return null;
    return _named(choiceName, choices, '"${spec['name']}" $field');
  }

  static T _named<T extends Enum>(
    String choiceName,
    List<T> choices,
    String what,
  ) =>
      choices.asNameMap()[choiceName] ??
      (throw ArgumentError(
        '$what must be one of ${choices.map((choice) => choice.name).join(', ')}',
      ));

  static List<String> _strings(Map<String, dynamic> spec, String field) {
    final List<dynamic> entries =
        _typed<List<dynamic>>(spec, field) ?? const [];
    if (!entries.every((entry) => entry is String)) {
      throw ArgumentError('"${spec['name']}" $field must be a list of text');
    }
    return entries.cast<String>();
  }

  static T? _typed<T>(Map<String, dynamic> spec, String field) {
    final Object? fieldValue = spec[field];
    if (fieldValue is! T?) {
      throw ArgumentError('"${spec['name']}" has the wrong type for $field');
    }
    return fieldValue;
  }
}

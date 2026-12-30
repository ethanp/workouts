// ignore_for_file: invalid_annotation_target

import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/features/workout_generation/location_equipment.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';

part 'workout_exercise.freezed.dart';
part 'workout_exercise.g.dart';

enum ExerciseModality {
  reps,
  timed,
  hold,
  mobility,
  breath;

  bool get usesReps =>
      this == ExerciseModality.reps ||
      this == ExerciseModality.mobility ||
      this == ExerciseModality.breath;

  bool get usesDuration =>
      this == ExerciseModality.timed ||
      this == ExerciseModality.hold ||
      this == ExerciseModality.mobility ||
      this == ExerciseModality.breath;
}

enum PlannedSetType { warmup, working }

@freezed
abstract class PlannedSet with _$PlannedSet {
  const factory PlannedSet({
    @Default(PlannedSetType.working) PlannedSetType type,
    int? reps,
    @JsonKey(name: 'weightKg')
    @NullableWeightKilogramsConverter()
    Weight? weight,
    @JsonKey(name: 'durationSeconds')
    @NullableDurationSecondsConverter()
    Duration? duration,
    int? unitRemaining,
    String? targetIntensity,
    String? note,
  }) = _PlannedSet;

  const PlannedSet._();

  bool get isWarmup => type == PlannedSetType.warmup;

  bool get isWorking => type == PlannedSetType.working;

  factory PlannedSet.fromJson(Map<String, dynamic> json) =>
      _$PlannedSetFromJson(json);

  /// Builds a fresh warmup-typed planned set, suitable for inserting at the
  /// head of an exercise's unlogged tail.
  ///
  /// Priority: copy [sibling] when given (so a 2nd/3rd warmup mirrors the
  /// first); else inherit cadence (reps/duration/unitRemaining) from the
  /// first working set in [exercise] but leave weight + targetIntensity
  /// null (warmups stay unprescribed for load and effort); else fall back
  /// to a modality-appropriate default.
  factory PlannedSet.newWarmup({
    required WorkoutExercise exercise,
    PlannedSet? sibling,
  }) {
    if (sibling != null) {
      return sibling.copyWith(type: PlannedSetType.warmup);
    }
    final firstWorkingSet = exercise.plannedSets
        .where((plannedSet) => plannedSet.isWorking)
        .firstOrNull;
    if (firstWorkingSet != null) {
      return PlannedSet(
        type: PlannedSetType.warmup,
        reps: firstWorkingSet.reps,
        duration: firstWorkingSet.duration,
        unitRemaining: firstWorkingSet.unitRemaining,
      );
    }
    return PlannedSet(
      type: PlannedSetType.warmup,
      reps: exercise.setMetrics.tracksReps ? 8 : null,
      duration: exercise.setMetrics.tracksDuration
          ? (exercise.workDuration ?? const Duration(seconds: 30))
          : null,
    );
  }

  static List<PlannedSet> listFromJsonString(String? plannedSetsJson) {
    if (plannedSetsJson == null || plannedSetsJson.isEmpty) {
      return const [];
    }
    final plannedSetValues = _decodePlannedSetValues(plannedSetsJson);
    return plannedSetValues
        .map(
          (plannedSetValue) =>
              PlannedSet.fromJson(_plannedSetJsonMap(plannedSetValue)),
        )
        .toList();
  }

  static List<dynamic> _decodePlannedSetValues(String plannedSetsJson) {
    final decoded = jsonDecode(plannedSetsJson);
    if (decoded is List<dynamic>) return decoded;
    if (decoded is String && decoded.isNotEmpty) {
      final doubleDecoded = jsonDecode(decoded);
      if (doubleDecoded is List<dynamic>) return doubleDecoded;
    }
    throw const FormatException('planned_sets must decode to a list');
  }

  static Map<String, dynamic> _plannedSetJsonMap(Object? plannedSetValue) {
    if (plannedSetValue is Map<String, dynamic>) return plannedSetValue;
    if (plannedSetValue is Map) {
      return Map<String, dynamic>.from(plannedSetValue);
    }
    if (plannedSetValue is String && plannedSetValue.isNotEmpty) {
      final decoded = jsonDecode(plannedSetValue);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('planned set entry must decode to a map');
  }

  static String listToJsonString(List<PlannedSet> plannedSets) =>
      jsonEncode(plannedSets.map((plannedSet) => plannedSet.toJson()).toList());

  static List<PlannedSet> fromLegacyPrescription({
    required ExerciseModality modality,
    required String prescription,
    required int targetSets,
  }) {
    if (targetSets <= 0) return const [];

    final reps = _legacyPrescriptionReps(prescription);
    final duration = _legacyPrescriptionDuration(prescription);

    return [
      for (var setIndex = 0; setIndex < targetSets; setIndex++)
        PlannedSet(
          reps: modality.usesReps ? reps : null,
          duration: modality.usesDuration ? duration : null,
        ),
    ];
  }

  static int? _legacyPrescriptionReps(String prescription) {
    final afterSetsMatch = RegExp(
      r'^\s*\d+\s*[×x]\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(prescription);
    if (afterSetsMatch != null) return int.parse(afterSetsMatch.group(1)!);

    final numberMatch = RegExp(r'(\d+)').firstMatch(prescription);
    if (numberMatch == null) return null;
    return int.parse(numberMatch.group(1)!);
  }

  static Duration? _legacyPrescriptionDuration(String prescription) {
    final secondsMatch = RegExp(
      r'(\d+)\s*(?:s|sec|secs|second|seconds)\b',
      caseSensitive: false,
    ).firstMatch(prescription);
    if (secondsMatch != null) {
      return Duration(seconds: int.parse(secondsMatch.group(1)!));
    }

    final minutesMatch = RegExp(
      r'(\d+)\s*(?:m|min|mins|minute|minutes)\b',
      caseSensitive: false,
    ).firstMatch(prescription);
    if (minutesMatch != null) {
      return Duration(minutes: int.parse(minutesMatch.group(1)!));
    }

    return null;
  }
}

@freezed
abstract class WorkoutExercise with _$WorkoutExercise {
  const factory WorkoutExercise({
    required String id,
    required String name,
    required ExerciseModality modality,
    required String prescription,
    @Default(1) int targetSets,
    String? equipment,
    @Default([]) List<String> cues,
    @NullableDurationSecondsConverter() Duration? setupDuration,
    @NullableDurationSecondsConverter() Duration? workDuration,
    @NullableDurationSecondsConverter() Duration? restDuration,

    /// Null until someone classifies the exercise.
    MuscleGroup? muscleGroup,

    /// Which part of the balanced plan this counts toward; null until known.
    TrainingKind? trainingKind,
    @Default([]) List<CareArea> looksAfter,
    @Default([]) List<PlannedSet> plannedSets,
    @Default(ExerciseSetMetricsStyle.repsOnly)
    ExerciseSetMetricsStyle setMetricsStyle,
    @Default(Sidedness.together) Sidedness sidedness,
    @EquipmentWeightsConverter()
    @Default(EquipmentWeights())
    EquipmentWeights equipmentWeights,
  }) = _WorkoutExercise;

  const WorkoutExercise._();

  factory WorkoutExercise.fromJson(Map<String, dynamic> json) =>
      _$WorkoutExerciseFromJson(json);

  /// Two easy sets with a minute's rest, for an exercise never planned before.
  WorkoutExercise withFirstSets() {
    final isTimed = setMetricsStyle == ExerciseSetMetricsStyle.durationOnly;
    return copyWith(
      plannedSets: List.filled(
        2,
        PlannedSet(
          reps: isTimed ? null : 8,
          duration: isTimed ? const Duration(seconds: 30) : null,
        ),
      ),
      targetSets: 2,
      restDuration: restDuration ?? const Duration(seconds: 60),
      prescription: '2 sets',
    );
  }

  /// The id a new library exercise called [name] is stored under. Library
  /// exercises are unique by name, so the name alone decides the id: two
  /// different names can never collide, and the same name always lands on
  /// the same row.
  static String libraryIdFor(String name) =>
      const Uuid().v5(Namespace.url.value, 'workouts-exercise:$name');

  int get effectiveTargetSets {
    final base = plannedSets.isNotEmpty ? plannedSets.length : targetSets;
    return base * sidedness.logsPerSet;
  }

  PlannedSet? plannedSetForLogIndex(int logIndex) {
    final int plannedIndex = logIndex ~/ sidedness.logsPerSet;
    if (logIndex < 0 || plannedIndex >= plannedSets.length) return null;
    return plannedSets[plannedIndex];
  }

  /// What one set was or should be, such as `8 reps`, `115lb`, `45s`. Empty
  /// when nothing is known about it.
  List<String> setValueLabels({
    int? reps,
    Weight? weight,
    Duration? duration,
    int? unitRemaining,
  }) => [
    if (reps != null) '$reps reps',
    if (weight.load case final load?) load.formatFor(this),
    if (duration != null) duration.formattedMinutesOrSeconds,
    if (unitRemaining != null) '$unitRemaining left in tank',
  ];

  int get warmupSetCount =>
      plannedSets.where((plannedSet) => plannedSet.isWarmup).length;

  int get workingSetCount =>
      plannedSets.where((plannedSet) => plannedSet.isWorking).length;

  String get prescriptionLabel {
    if (plannedSets.isEmpty) return prescription;
    return plannedSetsPrescriptionLabel(plannedSets, this);
  }

  ExerciseSetMetrics get setMetrics => ExerciseSetMetrics(setMetricsStyle);

  /// Whether every word of [searchText] appears in the name or equipment, in
  /// any order. Blank text matches.
  bool matchesSearch(String searchText) {
    final String searchable = '$name ${equipment ?? ''}'.toLowerCase();
    return searchText
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(searchable.contains);
  }

  bool get supportsAddedWeight => setMetrics.supportsAddedWeight;

  bool get _usesKettlebells {
    final exerciseText = '$name ${equipment ?? ''}'.toLowerCase();
    return exerciseText.contains('kettlebell') || exerciseText.contains('kb');
  }

  /// The unit its weights are shown and typed in.
  WeightUnit get weightUnit =>
      equipmentWeights.shownIn ??
      (_usesKettlebells ? WeightUnit.kilograms : WeightUnit.pounds);

  /// How far apart its weights are: as chosen, else what is usual for the
  /// equipment.
  WeightStep get weightStep {
    if (equipmentWeights.step case final chosen?) return chosen;
    if (_usesKettlebells) return const WeightStep(4, WeightUnit.kilograms);
    return switch (weightUnit) {
      WeightUnit.pounds => const WeightStep(5, WeightUnit.pounds),
      WeightUnit.kilograms => const WeightStep(2.5, WeightUnit.kilograms),
    };
  }

  /// The heaviest weight on the equipment at or below [weight], but never less
  /// than one step. A rounding away counts as on it, so 15.9 kg is 35 lb.
  /// Without a chosen step, pounds under 20 go by 2.5, as light dumbbells do.
  Weight loadAtOrBelow(Weight weight) {
    final bool isLightInPounds =
        equipmentWeights.step == null &&
        weightUnit == WeightUnit.pounds &&
        weight.pounds < 19.5;
    final WeightStep step = isLightInPounds
        ? const WeightStep(2.5, WeightUnit.pounds)
        : weightStep;
    return step.atOrBelow(weight);
  }

  /// [sets] with each load on a weight the equipment has, for a plan whose
  /// numbers nobody typed just now. Kettlebells and clubs stay as given: which
  /// ones exist is up to the place, not a step.
  List<PlannedSet> onEquipment(List<PlannedSet> sets) {
    final implement = LoadedImplement.of(
      name,
      equipment: equipment,
      kind: trainingKind,
    );
    if (implement == LoadedImplement.kettlebellOrClub) return sets;
    return [
      for (final set in sets)
        if (set.weight.load case final load?)
          set.copyWith(weight: loadAtOrBelow(load))
        else
          set,
    ];
  }

  /// The weight typed as [text] in [weightUnit]; null when it is no number.
  /// One that reads the same as a weight on the equipment is that weight, so
  /// "77" lb on a stack of 5 kg plates is 35 kg.
  Weight? weightFromInput(String text) {
    final Weight? typed = Weight.fromInput(text, weightUnit);
    if (typed == null) return null;
    final Weight onEquipment = weightStep.nearest(typed);
    return onEquipment.inputValue(weightUnit) == typed.inputValue(weightUnit)
        ? onEquipment
        : typed;
  }
}

extension WeightForExercise on Weight {
  String formatFor(WorkoutExercise exercise) => format(exercise.weightUnit);
}

ExerciseSetMetricsStyle inferSetMetricsStyle({
  required ExerciseModality modality,
  required List<PlannedSet> plannedSets,
}) {
  final hasWeightedSet = plannedSets.any(
    (plannedSet) => plannedSet.weight != null,
  );
  if (hasWeightedSet) return ExerciseSetMetricsStyle.repsAndWeight;

  final hasReps = plannedSets.any((plannedSet) => plannedSet.reps != null);
  final hasDuration = plannedSets.any(
    (plannedSet) => plannedSet.duration != null,
  );
  if (hasReps && hasDuration) return ExerciseSetMetricsStyle.repsAndDuration;
  if (hasDuration) return ExerciseSetMetricsStyle.durationOnly;
  if (hasReps) return ExerciseSetMetricsStyle.repsOnly;

  if (modality.usesReps && modality.usesDuration) {
    return ExerciseSetMetricsStyle.repsAndDuration;
  }
  if (modality.usesDuration) return ExerciseSetMetricsStyle.durationOnly;
  return ExerciseSetMetricsStyle.repsOnly;
}

String plannedSetsPrescriptionLabel(
  List<PlannedSet> plannedSets,
  WorkoutExercise exercise,
) => _PlannedSetLabelFormatter(plannedSets, exercise).label;

/// How an exercise's two sides are worked. Unless [together], planned reps and
/// holds are for each side.
enum Sidedness {
  together(
    label: 'Both together',
    planSuffix: '',
    sidesWorkedPerSet: 1,
    logsPerSet: 1,
  ),

  /// Sides swap from rep to rep, as in a dead bug, so one set covers both.
  alternating(
    label: 'Alternating sides',
    planSuffix: ' each side, alternating',
    sidesWorkedPerSet: 2,
    logsPerSet: 1,
  ),

  /// Every rep on one side before the other, so each side is logged.
  oneSideAtATime(
    label: 'One side at a time',
    planSuffix: ' each side',
    sidesWorkedPerSet: 2,
    logsPerSet: 2,
  );

  const Sidedness({
    required this.label,
    required this.planSuffix,
    required this.sidesWorkedPerSet,
    required this.logsPerSet,
  });

  final String label;

  /// Follows the planned numbers, as in "2 x 6 reps each side".
  final String planSuffix;

  /// How many times over the planned reps or hold are performed.
  final int sidesWorkedPerSet;

  final int logsPerSet;

  static Sidedness fromName(String? name) =>
      values.asNameMap()[name] ?? together;
}

class _PlannedSetLabelFormatter {
  const _PlannedSetLabelFormatter(this.plannedSets, this.exercise);

  final List<PlannedSet> plannedSets;
  final WorkoutExercise exercise;

  String get label {
    return '${_baseLabel()}${exercise.sidedness.planSuffix}';
  }

  String _baseLabel() {
    final groupedLabels = <String>[];
    final warmupCount = plannedSets
        .where((plannedSet) => plannedSet.isWarmup)
        .length;
    if (warmupCount > 0) groupedLabels.add('$warmupCount warmup');

    final workingSets = plannedSets
        .where((plannedSet) => plannedSet.isWorking)
        .toList();
    if (workingSets.isNotEmpty) {
      groupedLabels.add(_workingSetsLabel(workingSets));
    }

    if (groupedLabels.isEmpty) return '${plannedSets.length} sets';
    return groupedLabels.join(' + ');
  }

  String _workingSetsLabel(List<PlannedSet> workingSets) {
    final firstWorkingSet = workingSets.first;
    final allSame = workingSets.every(
      (plannedSet) =>
          plannedSet.reps == firstWorkingSet.reps &&
          plannedSet.weight == firstWorkingSet.weight &&
          plannedSet.duration == firstWorkingSet.duration &&
          plannedSet.targetIntensity == firstWorkingSet.targetIntensity,
    );
    if (!allSame) return '${workingSets.length} working';

    final targetLabel = _targetLabel(firstWorkingSet);
    if (targetLabel.isEmpty) return '${workingSets.length} working';
    return '${workingSets.length} x $targetLabel';
  }

  String _targetLabel(PlannedSet plannedSet) {
    final base = _baseTargetLabel(plannedSet);
    if (base.isEmpty) return '';
    final intensity = plannedSet.targetIntensity;
    if (intensity == null || intensity.isEmpty) return base;
    return '$base, $intensity';
  }

  String _baseTargetLabel(PlannedSet plannedSet) {
    if (plannedSet.reps != null) {
      if (plannedSet.weight.load case final load?) {
        return '${plannedSet.reps} @ ${load.formatFor(exercise)}';
      }
    }
    if (plannedSet.reps != null) return '${plannedSet.reps} reps';
    if (plannedSet.duration != null) {
      return '${plannedSet.duration!.inSeconds}s';
    }
    return '';
  }
}

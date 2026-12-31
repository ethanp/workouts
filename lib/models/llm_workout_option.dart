// ignore_for_file: invalid_annotation_target

import 'package:workouts/models/weight.dart';
import 'package:collection/collection.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

part 'llm_workout_option.freezed.dart';
part 'llm_workout_option.g.dart';

/// The one session the coach proposes for a request, as it replied: either one
/// it built ([blocks]) or the name of a saved workout.
@freezed
abstract class LlmWorkoutSession with _$LlmWorkoutSession {
  const factory LlmWorkoutSession({
    @Default('') String title,
    @Default('') String goal,

    /// One plain sentence on why; empty when the reply left it out.
    @Default('') String reason,
    @Default([]) List<LlmWorkoutBlock> blocks,

    /// Name of the library template the request meant; empty when built.
    @Default('') String savedWorkout,
  }) = _LlmWorkoutSession;

  factory LlmWorkoutSession.fromJson(Map<String, dynamic> json) =>
      _$LlmWorkoutSessionFromJson(json);
}

@freezed
abstract class LlmWorkoutBlock with _$LlmWorkoutBlock {
  const LlmWorkoutBlock._();

  const factory LlmWorkoutBlock({
    required String title,
    required String type,
    required int estimatedMinutes,
    required List<LlmExercise> exercises,
    String? description,
    @Default(1) int rounds,
  }) = _LlmWorkoutBlock;

  factory LlmWorkoutBlock.fromJson(Map<String, dynamic> json) =>
      _$LlmWorkoutBlockFromJson(json);

  static final _cardioOrSaunaTitle = RegExp(
    r'zone[\s-]*(2|two)|sauna|steam room|\bcardio\b',
    caseSensitive: false,
  );

  /// Cardio is a Watch workout, so a block of it (its cooldown included) or a
  /// sauna never belongs in a session.
  bool get isCardioOrSauna => _cardioOrSaunaTitle.hasMatch('$title $type');
}

@freezed
abstract class LlmExercise with _$LlmExercise {
  const LlmExercise._();

  const factory LlmExercise({
    required String name,
    required String prescription,
    @JsonKey(unknownEnumValue: ExerciseModality.reps)
    @Default(ExerciseModality.reps)
    ExerciseModality modality,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    ExerciseSetMetricsStyle? setMetricsStyle,
    @Default([]) List<PlannedSet> plannedSets,
    int? restSeconds,
    String? notes,
    @Default(Sidedness.together) Sidedness sidedness,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MuscleGroup? muscleGroup,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    TrainingKind? trainingKind,

    /// [CareArea] names; unknown ones are dropped on conversion.
    @JsonKey(fromJson: _namesFrom) @Default([]) List<String> looksAfter,
  }) = _LlmExercise;

  factory LlmExercise.fromJson(Map<String, dynamic> json) =>
      _$LlmExerciseFromJson(json);

  static final _cardioOrSaunaName = RegExp(
    r'zone[\s-]*(2|two)|sauna|steam room|\bcardio\b|treadmill|elliptical|'
    r'(stationary|exercise|assault|air|spin) bike|cycling|\brun(s|ning)?\b|'
    r'\bjog(s|ging)?\b|rowing machine|\brower\b|stair ?(climber|master)|'
    r'(incline|brisk) walk',
    caseSensitive: false,
  );

  static final _jumpingRunningOrHardBalance = RegExp(
    r'jump|\bhop(s|ping)?\b|plyo|\bbound(s|ing)?\b|skater|burpee|'
    r'\bskip(s|ping)?\b|sprint|\brun(s|ning)?\b|\bjog(s|ging)?\b|pistol|'
    r'bosu|balance board|golden rooster|'
    r'(single|one)[\s-](leg|foot)(?!.*(bridge|lying))',
    caseSensitive: false,
  );

  bool get isCardioOrSauna => _cardioOrSaunaName.hasMatch(name);

  /// Jumping, running or hard balance work, judged by the exercise's name.
  static bool isRuledOutByASoreAnkle(String exerciseName) =>
      _jumpingRunningOrHardBalance.hasMatch(exerciseName);
}

/// One change the coach makes to a draft. Rows are numbered from 1 across the
/// whole draft; anything no change names stays as it is.
sealed class const DraftChange();

/// The numbers of row [row] that [patch] names change; nothing else does.
class const AdjustRow(final int row, final ExercisePatch patch)
    extends DraftChange;

/// Row [row] becomes [exercise], a different one. Sets and rest it does not
/// give stay the row's.
class const ReplaceRow(final int row, final LlmExercise exercise)
    extends DraftChange;

class const RemoveRow(final int row) extends DraftChange;

/// The block holding row [row] is called [title] from now on.
class const RenameBlock(final int row, final String title) extends DraftChange;

/// What the session is called and why it fits; null leaves either as it is.
class const DescribeSession({final String? title, final String? reason})
    extends DraftChange;

/// A block the change creates. Additions and moves that name the same [title]
/// share it, in the order given.
class const NewDraftBlock(final String title, {final WorkoutBlockType? type});

/// [exercise] goes after [afterRow], in that row's block; 0 is the very start.
/// Additions that follow one another keep the order given, and an [afterRow]
/// past the last row means after the addition before. With [newBlock] it goes
/// in that block instead, which follows the block it would have joined.
class const AddRow(
  final int afterRow,
  final LlmExercise exercise, {
  final NewDraftBlock? newBlock,
}) extends DraftChange;

/// Row [row] goes after [afterRow], into that row's block; 0 is the very start.
/// With [newBlock] it goes in that block instead, which follows [afterRow]'s.
class const MoveRow(
  final int row,
  final int afterRow, {
  final NewDraftBlock? newBlock,
}) extends DraftChange;

/// The block holding [row] is done [rounds] times.
class const RepeatBlock(final int row, final int rounds) extends DraftChange;

/// New numbers for one exercise, under the field names `WorkoutTemplateEdit`
/// takes: `sets`, `reps`, `durationSeconds`, `weightKg`, `restSeconds`,
/// `sidedness`, or `plannedSets` to give every set. Unlike a template edit,
/// warm-up sets stay, and [onlySet] can aim at one working set.
class ExercisePatch {
  ExercisePatch._(this._changes, this.onlySet);

  /// Throws [FormatException] for a field or value it does not know.
  factory ExercisePatch.fromJson(Object? given, {Object? set}) {
    final changes = {if (given is Map<String, dynamic>) ...given};
    // The coach also puts `set` among the changes.
    set ??= changes.remove('set');
    // Null means "not changed" everywhere but for the weight, where it means
    // "no weight".
    changes.removeWhere((field, value) => value == null && field != 'weightKg');
    if (changes.isEmpty) {
      throw const FormatException('`changes` must name a field');
    }
    for (final MapEntry(:key, :value) in changes.entries) {
      final isReadable = switch (key) {
        'sets' => value is int && value > 0,
        'reps' || 'durationSeconds' => value is int && value > 0,
        'restSeconds' => value is int && value >= 0,
        'weightKg' => value == null || value is num && value >= 0,
        'sidedness' => Sidedness.values.asNameMap().containsKey(value),
        'plannedSets' => value is List && value.isNotEmpty,
        _ => false,
      };
      if (!isReadable) throw FormatException('Cannot read `$key`: $value');
    }
    final onlySet = switch (set) {
      null => null,
      'last' => _lastSet,
      final int number when number > 0 => number,
      _ => throw FormatException('Cannot read `set`: $set'),
    };
    if (onlySet != null &&
        (changes.containsKey('sets') || changes.containsKey('plannedSets'))) {
      throw const FormatException('One set cannot change how many there are');
    }
    return ExercisePatch._(changes, onlySet);
  }

  /// The numbers [proposed] gives for [current], the same exercise: only what
  /// differs. Warm-ups it leaves out stay.
  factory restating(LlmExercise proposed, WorkoutExercise current) {
    var sets = proposed.plannedSets;
    if (sets.isNotEmpty && !sets.any((set) => set.isWarmup)) {
      sets = [...current.plannedSets.where((set) => set.isWarmup), ...sets];
    }
    final isSame =
        sets.isEmpty ||
        const ListEquality<PlannedSet>(_SameNumbers())
            .equals(sets, current.plannedSets);
    return ExercisePatch._({
      if (!isSame) 'plannedSets': [for (final set in sets) set.toJson()],
      'restSeconds': ?proposed.restSeconds,
    }, null);
  }

  static const _lastSet = -1;
  static const _setFields = {'sets', 'reps', 'durationSeconds', 'weightKg'};

  /// Loads closer than this are the same one, told in another unit.
  static const _sameKilograms = 0.05;

  final Map<String, dynamic> _changes;

  /// The one working set to change, counting from 1; null changes them all.
  final int? onlySet;

  /// [exercise] itself when nothing differs. Throws [FormatException] when
  /// [onlySet] names a set it does not have.
  WorkoutExercise appliedTo(WorkoutExercise exercise) {
    final sets = _setsAfter(exercise);
    final rest = _changes.containsKey('restSeconds')
        ? Duration(seconds: _changes['restSeconds'] as int)
        : exercise.restDuration;
    final sidedness = _changes.containsKey('sidedness')
        ? Sidedness.fromName(_changes['sidedness'] as String)
        : exercise.sidedness;
    if (const ListEquality<PlannedSet>().equals(sets, exercise.plannedSets) &&
        rest == exercise.restDuration &&
        sidedness == exercise.sidedness) {
      return exercise;
    }
    return exercise.copyWith(
      plannedSets: sets,
      targetSets: sets.isEmpty ? exercise.targetSets : sets.length,
      restDuration: rest,
      sidedness: sidedness,
    );
  }

  List<PlannedSet> _setsAfter(WorkoutExercise exercise) {
    if (_changes['plannedSets'] case final List<dynamic> given) {
      return [
        for (final set in given)
          PlannedSet.fromJson(set as Map<String, dynamic>),
      ];
    }
    if (!_changes.keys.any(_setFields.contains)) return exercise.plannedSets;

    final planned = exercise.plannedSets.isEmpty
        ? List.filled(exercise.targetSets, const PlannedSet())
        : exercise.plannedSets;
    var working = planned.where((set) => set.isWorking).toList();
    final count = _changes['sets'] as int? ?? working.length;
    if (working.isEmpty) working = [const PlannedSet()];
    working = [
      for (var index = 0; index < count; index++)
        working[index < working.length ? index : working.length - 1],
    ];
    final target = onlySet == _lastSet ? working.length : onlySet;
    if (target != null && target > working.length) {
      throw FormatException('${exercise.name} has no set $target');
    }
    return [
      ...planned.where((set) => set.isWarmup),
      for (final (index, set) in working.indexed)
        target == null || index == target - 1 ? _patched(set) : set,
    ];
  }

  /// Reps replace a time and a time replaces reps, as in a template edit.
  PlannedSet _patched(PlannedSet set) {
    var patched = set;
    if (_changes['reps'] case final int reps) {
      patched = patched.copyWith(reps: reps, duration: null);
    }
    if (_changes['durationSeconds'] case final int seconds) {
      patched = patched.copyWith(
        duration: Duration(seconds: seconds),
        reps: null,
      );
    }
    if (_changes.containsKey('weightKg')) {
      final kilograms = (_changes['weightKg'] as num?)?.toDouble();
      final held = patched.weight?.kilograms;
      final isSameLoad =
          kilograms != null &&
          held != null &&
          (held - kilograms).abs() < _sameKilograms;
      if (!isSameLoad) {
        patched = patched.copyWith(
          weight: kilograms == null ? null : Weight.kilograms(kilograms),
        );
      }
    }
    return patched;
  }
}

/// Sets alike in everything but their notes; no weight is the same as zero.
class const _SameNumbers() extends DefaultEquality<PlannedSet> {
  @override
  bool equals(Object? first, Object? second) =>
      first is PlannedSet &&
      second is PlannedSet &&
      first.type == second.type &&
      first.reps == second.reps &&
      first.duration == second.duration &&
      ((first.weight?.kilograms ?? 0) - (second.weight?.kilograms ?? 0)).abs() <
          ExercisePatch._sameKilograms;
}

/// The coach sometimes sends one name where a list is asked for.
List<String> _namesFrom(Object? json) => switch (json) {
  String() => [json],
  List() => json.whereType<String>().toList(),
  _ => const [],
};

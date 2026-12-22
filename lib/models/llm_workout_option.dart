// ignore_for_file: invalid_annotation_target

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_kind.dart';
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
    @Default(false) bool isUnilateral,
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

/// Row [row] becomes [exercise].
class const ReplaceRow(final int row, final LlmExercise exercise)
    extends DraftChange;

class const RemoveRow(final int row) extends DraftChange;

/// [exercise] goes after [afterRow], in that row's block; 0 is the very start.
class const AddRow(final int afterRow, final LlmExercise exercise)
    extends DraftChange;

/// Row [row] goes after [afterRow], into that row's block; 0 is the very start.
class const MoveRow(final int row, final int afterRow) extends DraftChange;

/// The block holding [row] is done [rounds] times.
class const RepeatBlock(final int row, final int rounds) extends DraftChange;

/// The coach sometimes sends one name where a list is asked for.
List<String> _namesFrom(Object? json) => switch (json) {
  String() => [json],
  List() => json.whereType<String>().toList(),
  _ => const [],
};

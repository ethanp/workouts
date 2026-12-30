// ignore_for_file: invalid_annotation_target

import 'package:collection/collection.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/session_clock.dart';
import 'package:workouts/models/uncounted_stretch.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

part 'session.freezed.dart';
part 'session.g.dart';

@freezed
abstract class SessionSetLog with _$SessionSetLog {
  const factory SessionSetLog({
    required String id,
    required String sessionBlockId,
    required String exerciseId,
    required int setIndex,
    @JsonKey(name: 'weightKg')
    @NullableWeightKilogramsConverter()
    Weight? weight,
    int? reps,
    @NullableDurationSecondsConverter() Duration? duration,
    int? unitRemaining,

    /// When the set was done; null on sets logged before this was kept.
    DateTime? loggedAt,
  }) = _SessionSetLog;

  const SessionSetLog._();

  factory SessionSetLog.fromJson(Map<String, dynamic> json) =>
      _$SessionSetLogFromJson(json);
}

@freezed
abstract class SessionBlock with _$SessionBlock {
  const factory SessionBlock({
    required String id,
    required String sessionId,
    required WorkoutBlockType type,
    required int blockIndex,
    required List<WorkoutExercise> exercises,
    required List<SessionSetLog> logs,
    @DurationSecondsConverter() required Duration targetDuration,
    @NullableDurationSecondsConverter() Duration? actualDuration,
    String? notes,
    int? roundIndex,
    int? totalRounds,
  }) = _SessionBlock;

  const SessionBlock._();

  factory SessionBlock.fromJson(Map<String, dynamic> json) =>
      _$SessionBlockFromJson(json);

  /// "Round 1 of 3"; null for a block done once.
  String? get roundLabel => roundIndex == null || totalRounds == null
      ? null
      : 'Round $roundIndex of $totalRounds';

  /// Identity-only projection of `exercises` for filtering by id.
  Set<String> get exerciseIds =>
      exercises.map((exercise) => exercise.id).toSet();
}

@freezed
abstract class Session with _$Session {
  const factory Session({
    required String id,
    required String templateId,
    required DateTime startedAt,
    DateTime? completedAt,
    @NullableDurationSecondsConverter() Duration? duration,
    String? notes,
    String? feeling,
    int? averageHeartRate,
    int? maxHeartRate,
    required List<SessionBlock> blocks,
    @Default(false) bool isPaused,
    DateTime? pausedAt,
    @Default(Duration.zero)
    @DurationSecondsConverter()
    Duration totalPausedDuration,

    /// Disjoint. Their lengths are part of [totalPausedDuration], which also
    /// counts pauses finished before stretches were kept.
    @Default(<UncountedStretch>[]) List<UncountedStretch> uncountedStretches,
    DateTime? updatedAt,
  }) = _Session;

  const Session._();

  /// The set done most recently, in whichever exercise.
  SessionSetLog? get lastLoggedSet => blocks
      .expand((block) => block.logs)
      .where((log) => log.loggedAt != null)
      .sortedBy((log) => log.loggedAt!)
      .lastOrNull;

  factory Session.fromJson(Map<String, dynamic> json) =>
      _$SessionFromJson(json);

  bool get isComplete => completedAt != null;

  bool get isInProgress => completedAt == null;

  SessionClock get clock => SessionClock(
    startedAt: startedAt,
    stoppedAt: completedAt ?? pausedAt,
    uncountedStretches: uncountedStretches,
  );

  /// When the session clock would have started had it never been paused.
  DateTime get clockStartedAt => startedAt.add(totalPausedDuration);

  /// Time spent in the session, pauses left out. Never negative.
  Duration elapsedAt(DateTime now) {
    final DateTime clockReadAt = isPaused ? pausedAt ?? now : now;
    final Duration elapsed = clockReadAt.difference(clockStartedAt);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  /// The last instant the clock counts: [now], or the start of the running
  /// pause.
  DateTime clockEndAt(DateTime now) => isPaused ? pausedAt ?? now : now;

  /// How much of the clock shown at [now] was counted after [instant].
  Duration countedSince(DateTime instant, {required DateTime now}) {
    final DateTime end = clockEndAt(now);
    Duration counted = end.difference(instant);
    for (final stretch in uncountedStretches) {
      counted -= stretch.after(instant) - stretch.after(end);
    }
    if (counted.isNegative) return Duration.zero;
    final Duration elapsed = elapsedAt(now);
    return counted < elapsed ? counted : elapsed;
  }

  /// The instant since which the clock has counted [length], stepping over
  /// pauses and earlier cuts; the start when it shows less.
  DateTime instantCountingBack(Duration length, {required DateTime now}) {
    final Duration elapsed = elapsedAt(now);
    Duration stillToCount = length < elapsed ? length : elapsed;
    final earlier = uncountedStretches.sortedBy((stretch) => stretch.from);
    DateTime instant = clockEndAt(now);
    while (earlier.isNotEmpty &&
        earlier.last.to.isAfter(instant.subtract(stillToCount))) {
      final UncountedStretch passed = earlier.removeLast();
      final Duration countedAfterIt = instant.difference(passed.to);
      if (!countedAfterIt.isNegative) stillToCount -= countedAfterIt;
      if (passed.from.isBefore(instant)) instant = passed.from;
    }
    return instant.subtract(stillToCount);
  }

  /// The instant in this session when the wall clock read [hour]:[minute], or
  /// null when it never did. The start's own minute means the start.
  DateTime? instantAtClockTime(int hour, int minute, {required DateTime now}) {
    final DateTime end = clockEndAt(now).toLocal();
    DateTime instant = DateTime(end.year, end.month, end.day, hour, minute);
    if (instant.isAfter(end)) {
      instant = DateTime(end.year, end.month, end.day - 1, hour, minute);
    }
    if (!instant.add(const Duration(minutes: 1)).isAfter(startedAt)) {
      return null;
    }
    return instant.isBefore(startedAt) ? startedAt : instant;
  }

  /// This session with the clock cut back to what it showed at [instant]. The
  /// cut absorbs any pause or earlier cut it reaches, and is the last of
  /// [uncountedStretches].
  Session withClockCutSince(DateTime instant, {required DateTime now}) {
    final DateTime end = clockEndAt(now);
    DateTime from = instant.isBefore(startedAt) ? startedAt : instant;
    if (from.isAfter(end)) from = end;
    final Duration cut = countedSince(from, now: now);
    final kept = <UncountedStretch>[];
    for (final stretch in uncountedStretches.sortedBy(
      (stretch) => stretch.from,
    )) {
      if (!stretch.to.isAfter(from)) {
        kept.add(stretch);
      } else if (stretch.from.isBefore(from)) {
        from = stretch.from;
      }
    }
    return copyWith(
      totalPausedDuration: totalPausedDuration + cut,
      uncountedStretches: [
        ...kept,
        UncountedStretch(from: from, to: end, removesHeartRate: true),
      ],
    );
  }

  /// Looks up a block by id. Throws when not found rather than returning
  /// null because every existing caller depends on the block being present
  /// (the id came from this session in the first place); a missing block is
  /// a programmer error worth surfacing loudly.
  SessionBlock blockById(String blockId) => blocks.firstWhere(
    (block) => block.id == blockId,
    orElse: () => throw StateError('Block $blockId not found in session $id'),
  );
}

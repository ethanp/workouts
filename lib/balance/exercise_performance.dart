import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// One logged working set. A side of a one-sided exercise is its own set.
class const PerformedSet({
  final Weight? weight,
  final int? reps,
  final Duration? duration,
}) {
  /// Beyond this, extra reps say more about endurance than strength.
  static const _mostRepsThatStillMeasureStrength = 12;

  /// Estimated one-rep strength (Epley: weight x (1 + reps / 30)), so that
  /// five reps at more weight can beat more reps at less. Epley because it
  /// stays sensible over the rep range trained here; a single is taken as it is.
  double? get estimatedStrengthKilograms {
    final Weight? weight = this.weight.load;
    final reps = this.reps;
    if (weight == null) return null;
    if (reps == null || reps < 1) return null;
    if (reps == 1) return weight.kilograms;
    return weight.kilograms *
        (1 + math.min(reps, _mostRepsThatStillMeasureStrength) / 30);
  }

  /// "45 lb x 5".
  String label(WeightUnit unit) {
    final Weight? weight = this.weight.load;
    if (weight == null) return repsOrTimeLabel;
    return '${weight.spacedLabel(unit)} x ${reps ?? repsOrTimeLabel}';
  }

  String get repsOrTimeLabel {
    if (reps != null) return '$reps reps';
    return '${duration?.inSeconds ?? 0} s';
  }
}

extension SpacedWeightLabel on Weight {
  String spacedLabel(WeightUnit unit) => '${inputValue(unit)} ${unit.label}';
}

/// The working sets of one exercise in one session, across all its rounds.
/// Warmup sets are never part of it.
class const ExercisePerformance({
  required final String sessionId,
  required final DateTime performedAt,

  /// As the session prescribed it.
  required final WorkoutExercise exercise,
  required final List<PerformedSet> workingSets,

  /// Every planned working rep was logged, and where the plan asked for one
  /// weight, all at the heaviest weight used.
  required final bool everyPlannedRepDone,
}) {
  /// Library exercises are unique by name, so the name is what ties one
  /// session's exercise to another's.
  static String exerciseKey(WorkoutExercise exercise) =>
      exercise.name.trim().toLowerCase();

  String get key => exerciseKey(exercise);

  static List<ExercisePerformance> allIn(Session session) {
    final blocksByExercise = <String, List<SessionBlock>>{};
    final exerciseByKey = <String, WorkoutExercise>{};
    for (final block in session.blocks) {
      for (final exercise in block.exercises) {
        final key = exerciseKey(exercise);
        exerciseByKey[key] = exercise;
        blocksByExercise.putIfAbsent(key, () => []).add(block);
      }
    }
    return [
      for (final MapEntry(:key, value: blocks) in blocksByExercise.entries)
        ?_inBlocks(session, exerciseByKey[key]!, blocks.toSet()),
    ];
  }

  static ExercisePerformance? _inBlocks(
    Session session,
    WorkoutExercise exercise,
    Set<SessionBlock> blocks,
  ) {
    final workingSets = <PerformedSet>[];
    final plannedLogs = <SessionSetLog?>[];
    final plannedReps = <int?>[];
    final plannedWeights = <Weight?>{};
    for (final block in blocks) {
      final placedOnce = {
        for (final placed in block.exercises) placed.id: placed,
      };
      for (final placed in placedOnce.values) {
        if (exerciseKey(placed) != exerciseKey(exercise)) continue;
        final logs = block.logs
            .where((log) => log.exerciseId == placed.id)
            .sortedBy<num>((log) => log.setIndex);
        workingSets.addAll([
          for (final log in logs)
            if (placed.plannedSetForLogIndex(log.setIndex)?.isWarmup != true)
              PerformedSet(
                weight: log.weight,
                reps: log.reps,
                duration: log.duration,
              ),
        ]);
        for (
          var logIndex = 0;
          logIndex < placed.plannedSets.length * placed.sidesPerSet;
          logIndex++
        ) {
          final plannedSet = placed.plannedSetForLogIndex(logIndex)!;
          if (plannedSet.isWarmup) continue;
          plannedReps.add(plannedSet.reps);
          plannedWeights.add(plannedSet.weight);
          plannedLogs.add(
            logs.firstWhereOrNull((log) => log.setIndex == logIndex),
          );
        }
      }
    }
    if (workingSets.isEmpty) return null;

    final heaviest = _heaviest(workingSets);
    var everyPlannedRepDone = plannedLogs.isNotEmpty;
    for (final (slot, log) in plannedLogs.indexed) {
      final wanted = plannedReps[slot];
      if (wanted == null || log == null || (log.reps ?? 0) < wanted) {
        everyPlannedRepDone = false;
      } else if (plannedWeights.length == 1 && log.weight.load != heaviest) {
        everyPlannedRepDone = false;
      }
    }
    return ExercisePerformance(
      sessionId: session.id,
      performedAt: session.startedAt,
      exercise: exercise,
      workingSets: workingSets,
      everyPlannedRepDone: everyPlannedRepDone,
    );
  }

  static Weight? _heaviest(List<PerformedSet> sets) => maxBy(
    sets.map((performed) => performed.weight.load).nonNulls,
    (weight) => weight.kilograms,
  );

  Weight? get heaviestWeight => _heaviest(workingSets);

  /// The set with the highest estimated strength; null without weighted reps.
  PerformedSet? get strongestSet => maxBy(
    workingSets.where(
      (performed) => performed.estimatedStrengthKilograms != null,
    ),
    (performed) => performed.estimatedStrengthKilograms!,
  );
}

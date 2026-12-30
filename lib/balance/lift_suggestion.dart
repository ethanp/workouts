import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

enum LiftChange() {
  heavier,
  same,
  lighter,

  /// Nothing weighted to suggest: show last time only.
  noWeight,
}

/// What to do on a lift, with the past sets it comes from. It never changes a
/// template.
class const LiftSuggestion({
  required final DateTime lastPerformedAt,
  required final List<PerformedSet> lastSets,
  required final WeightUnit unit,
  required final Sidedness sidedness,
  final Weight? lastWeight,
  final Weight? suggestedWeight,
  required final LiftChange change,

  /// One sentence on why.
  required final String why,
}) {
  /// Kilogram storage makes equal weights differ in the last digits.
  static const _sameWeightKilograms = 0.05;

  static final _barbell = RegExp(r'barbell|trap bar|hex bar');
  static final _fixedWeights = RegExp(r'kettlebell|\bkb\b|club|\bmace');

  static LiftSuggestion? fromHistory(
    TrainingHistory history,
    WorkoutExercise exercise,
    List<Weight> availableWeights,
  ) {
    final last = history
        .performancesByExercise[ExercisePerformance.exerciseKey(exercise)]
        ?.lastOrNull;
    if (last == null) return null;

    LiftSuggestion suggest(LiftChange change, Weight? weight, String why) =>
        LiftSuggestion(
          lastPerformedAt: last.performedAt,
          lastSets: last.workingSets,
          unit: exercise.weightUnit,
          sidedness: exercise.sidedness,
          lastWeight: last.heaviestWeight,
          suggestedWeight: weight,
          change: change,
          why: why,
        );

    final lastWeight = last.heaviestWeight;
    if (lastWeight == null) {
      return suggest(LiftChange.noWeight, null, 'This is what you did last.');
    }

    final gear = '${exercise.name} ${exercise.equipment ?? ''}'.toLowerCase();
    final usesFixedWeights = _fixedWeights.hasMatch(gear);
    final daysSince = history.daysAgo(last.performedAt);
    if (daysSince >= ReturnAfterGap.shortestGapDays) {
      final away =
          'It has been ${daysSince ~/ 7} weeks since you last did this';
      final target = Weight.kilograms(
        lastWeight.kilograms * (1 - _shareToDrop(daysSince)),
      );
      final lighter = usesFixedWeights
          ? _heaviestAtOrBelow(availableWeights, target, lastWeight)
          : exercise.equipmentWeights.step?.atOrBelow(target) ??
                _roundedDown(target, exercise.weightUnit);
      if (lighter == null ||
          lighter.kilograms >= lastWeight.kilograms - _sameWeightKilograms) {
        return suggest(
          LiftChange.same,
          lastWeight,
          '$away, so take it easy at first.',
        );
      }
      return suggest(LiftChange.lighter, lighter, '$away, so start lighter.');
    }

    if (!last.everyPlannedRepDone) {
      return suggest(
        LiftChange.same,
        lastWeight,
        last.workingSets.every((performed) => performed.reps == null)
            ? 'Same weight as last time.'
            : 'Get every planned rep here before adding weight.',
      );
    }
    final heavier = usesFixedWeights
        ? _nextUp(availableWeights, lastWeight)
        : _barbell.hasMatch(gear)
        ? exercise.weightStep.above(lastWeight)
        : null;
    if (heavier == null) {
      return suggest(LiftChange.same, lastWeight, 'Every rep went in.');
    }
    return suggest(LiftChange.heavier, heavier, 'Every rep went in last time.');
  }

  static double _shareToDrop(int daysSince) => switch (daysSince) {
    < 6 * 7 => 0.10,
    < 12 * 7 => 0.15,
    < 24 * 7 => 0.20,
    _ => 0.25,
  };

  static Weight? _nextUp(List<Weight> available, Weight from) => minBy(
    available.where(
      (weight) => weight.kilograms > from.kilograms + _sameWeightKilograms,
    ),
    (weight) => weight.kilograms,
  );

  /// The heaviest weight that exists at or below [target]; failing that the
  /// lightest below [lastWeight].
  static Weight? _heaviestAtOrBelow(
    List<Weight> available,
    Weight target,
    Weight lastWeight,
  ) =>
      maxBy(
        available.where(
          (weight) =>
              weight.kilograms <= target.kilograms + _sameWeightKilograms,
        ),
        (weight) => weight.kilograms,
      ) ??
      minBy(
        available.where(
          (weight) =>
              weight.kilograms < lastWeight.kilograms - _sameWeightKilograms,
        ),
        (weight) => weight.kilograms,
      );

  static Weight _roundedDown(Weight target, WeightUnit unit) {
    final displayed = unit == WeightUnit.pounds
        ? target.pounds
        : target.kilograms;
    final step = displayed >= 20 ? 5.0 : 2.5;
    final rounded = math.max(step, ((displayed + 0.01) / step).floor() * step);
    return unit == WeightUnit.pounds
        ? Weight.pounds(rounded)
        : Weight.kilograms(rounded);
  }

  /// "45 lb x 5, three sets".
  String get lastTimeLabel {
    final first = lastSets.first;
    final allAlike = lastSets.every(
      (performed) =>
          performed.weight == first.weight &&
          performed.reps == first.reps &&
          performed.duration == first.duration,
    );
    if (!allAlike) {
      final sameWeight = lastSets.every(
        (performed) => performed.weight == first.weight,
      );
      final listed =
          sameWeight &&
              first.weight.load != null &&
              lastSets.every((performed) => performed.reps != null)
          ? '${first.weight!.spacedLabel(unit)} x '
                '${lastSets.map((performed) => performed.reps).join(', ')}'
          : lastSets.map((performed) => performed.label(unit)).join(', ');
      return sidedness == Sidedness.oneSideAtATime
          ? '$listed, side by side'
          : listed;
    }
    return '${first.label(unit)}, $_setCountLabel';
  }

  String get _setCountLabel {
    if (sidedness != Sidedness.oneSideAtATime) {
      return _counted(lastSets.length, 'set');
    }
    final fullSets = lastSets.length ~/ 2;
    if (lastSets.length.isEven) {
      return '${_counted(fullSets, 'set')} each side';
    }
    if (fullSets == 0) return 'one side only';
    return '${_counted(fullSets, 'set')} each side and one more side';
  }

  static String _counted(int count, String noun) {
    const words = [
      'no', 'one', 'two', 'three', 'four', 'five', //
      'six', 'seven', 'eight', 'nine', 'ten',
    ];
    final number = count < words.length ? words[count] : '$count';
    return '$number ${count == 1 ? noun : '${noun}s'}';
  }

  /// "45 lb x 5, three sets. Try 50."
  String get label {
    final suggested = suggestedWeight?.inputValue(unit);
    return switch (change) {
      LiftChange.heavier => '$lastTimeLabel. Try $suggested.',
      LiftChange.same => '$lastTimeLabel. Stay at $suggested.',
      LiftChange.lighter => '$lastTimeLabel. Start back at $suggested.',
      LiftChange.noWeight => '$lastTimeLabel.',
    };
  }
}

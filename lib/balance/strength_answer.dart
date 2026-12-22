import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The best set of one move in one session.
class const StrengthPoint({
  required final DateTime performedAt,
  required final PerformedSet bestSet,
}) {
  double get estimatedStrengthKilograms => bestSet.estimatedStrengthKilograms!;
}

/// One weighted lift or kettlebell move over the last 8 weeks.
class const StrengthMove({
  required final String name,
  required final WeightUnit unit,

  /// Oldest first, never empty.
  required final List<StrengthPoint> points,
  required final AnswerVerdict verdict,
  final StrengthPoint? bestInLastFourWeeks,
  final StrengthPoint? bestInFourWeeksBefore,

  /// The latest way it was logged.
  required final WorkoutExercise exercise,
});

/// Progress toward an active goal that names a weight, reps and a move.
class const StrengthGoalProgress({
  required final String goalTitle,
  required final String moveName,
  required final Weight targetWeight,
  required final int targetReps,
  required final WeightUnit unit,
  required final PerformedSet bestSet,

  /// Estimated strength now against the target's, 1 at most.
  required final double share,

  /// A logged set met both the weight and the reps.
  required final bool reached,
});

/// Are the main lifts and kettlebell moves getting stronger?
class const StrengthAnswer({
  required super.verdict,
  required super.sentence,

  /// Most often trained first.
  required final List<StrengthMove> moves,
  required final List<StrengthGoalProgress> goalProgress,
}) extends ProgressAnswer {
  /// Smaller changes in estimated strength are day-to-day noise.
  static const _smallestShareChange = 0.025;

  factory fromHistory(TrainingHistory history) {
    final moves = [
      for (final performances in history.performancesByExercise.values)
        ?_move(history, performances),
    ].sortedBy<num>((move) => -move.points.length);
    final compared = moves
        .where((move) => move.verdict != AnswerVerdict.notEnoughYet)
        .toList();
    final better = compared
        .where((move) => move.verdict == AnswerVerdict.better)
        .toList();
    final worse = compared
        .where((move) => move.verdict == AnswerVerdict.worse)
        .toList();
    final verdict = compared.isEmpty
        ? AnswerVerdict.notEnoughYet
        : better.length > worse.length
        ? AnswerVerdict.better
        : worse.length > better.length
        ? AnswerVerdict.worse
        : AnswerVerdict.steady;
    return StrengthAnswer(
      verdict: verdict,
      sentence: switch (verdict) {
        AnswerVerdict.notEnoughYet =>
          'Not enough lifting logged yet to compare two months.',
        AnswerVerdict.better => _changedSentence(better, compared, 'up'),
        AnswerVerdict.worse => _changedSentence(worse, compared, 'down'),
        AnswerVerdict.steady =>
          better.isEmpty
              ? 'Your best sets are holding where they were.'
              : 'Some best sets are up and some are down.',
      },
      moves: moves,
      goalProgress: [
        for (final goal in history.goals)
          if (goal.isActive) ?_goalProgress(goal, moves),
      ],
    );
  }

  @override
  String get title => 'Strength';

  /// The move to show for the whole answer: one that moved the way the
  /// verdict says, else one that could be compared, else the most trained.
  StrengthMove? get mainMove =>
      moves.firstWhereOrNull((move) => move.verdict == verdict) ??
      moves.firstWhereOrNull(
        (move) => move.verdict != AnswerVerdict.notEnoughYet,
      ) ??
      moves.firstOrNull;

  static String _changedSentence(
    List<StrengthMove> changed,
    List<StrengthMove> compared,
    String direction,
  ) {
    if (changed.length > 1) {
      return 'Best sets are $direction on ${changed.length} of '
          '${compared.length} lifts.';
    }
    final move = changed.single;
    return '${move.name} is $direction: '
        '${move.bestInLastFourWeeks!.bestSet.label(move.unit)}, '
        'from ${move.bestInFourWeeksBefore!.bestSet.label(move.unit)}.';
  }

  static StrengthMove? _move(
    TrainingHistory history,
    List<ExercisePerformance> performances,
  ) {
    final exercise = performances.last.exercise;
    if (exercise.trainingKind
        case TrainingKind.pilatesBall || TrainingKind.chiGongMobility) {
      return null;
    }
    // Rounds and repeat placements in one day are one data point.
    final bestByDay = <int, StrengthPoint>{};
    for (final performance in performances) {
      final bestSet = performance.strongestSet;
      final daysAgo = history.daysAgo(performance.performedAt);
      if (bestSet == null ||
          daysAgo >= 2 * TrainingHistory.comparisonWindowDays) {
        continue;
      }
      final point = StrengthPoint(
        performedAt: performance.performedAt,
        bestSet: bestSet,
      );
      final sameDay = bestByDay[daysAgo];
      if (sameDay == null ||
          point.estimatedStrengthKilograms >
              sameDay.estimatedStrengthKilograms) {
        bestByDay[daysAgo] = point;
      }
    }
    if (bestByDay.isEmpty) return null;

    final points = bestByDay.values.sortedBy((point) => point.performedAt);
    final recent = points
        .where((point) => history.isInLastFourWeeks(point.performedAt))
        .toList();
    final earlier = points
        .where((point) => history.isInFourWeeksBefore(point.performedAt))
        .toList();
    final recentBest = maxBy(
      recent,
      (point) => point.estimatedStrengthKilograms,
    );
    final earlierBest = maxBy(
      earlier,
      (point) => point.estimatedStrengthKilograms,
    );
    var verdict = AnswerVerdict.notEnoughYet;
    if (recent.length >= ProgressAnswer.fewestPointsPerWindow &&
        earlier.length >= ProgressAnswer.fewestPointsPerWindow) {
      final change =
          recentBest!.estimatedStrengthKilograms /
              earlierBest!.estimatedStrengthKilograms -
          1;
      verdict = change.abs() < _smallestShareChange
          ? AnswerVerdict.steady
          : change > 0
          ? AnswerVerdict.better
          : AnswerVerdict.worse;
    }
    return StrengthMove(
      name: exercise.name,
      unit: exercise.weightUnit,
      points: points,
      verdict: verdict,
      bestInLastFourWeeks: recentBest,
      bestInFourWeeksBefore: earlierBest,
      exercise: exercise,
    );
  }

  /// "225x5 squat set", "225 lb x 5 back squat".
  static final _weightByRepsGoal = RegExp(
    r'^\s*(\d+(?:\.\d+)?)\s*(lbs?|kg)?\s*[x×]\s*(\d+)\s+'
    r'([a-z][a-z -]*?)(?:\s+sets?)?\s*$',
    caseSensitive: false,
  );

  /// Lighter than this without a unit is more likely "sets x reps".
  static const _lightestBelievableTarget = 20.0;

  /// Null unless the title can only mean one move.
  static StrengthGoalProgress? _goalProgress(
    FitnessGoal goal,
    List<StrengthMove> moves,
  ) {
    final parsed = _weightByRepsGoal.firstMatch(goal.title);
    if (parsed == null) return null;
    final amount = double.parse(parsed.group(1)!);
    final statedUnit = parsed.group(2)?.toLowerCase();
    final reps = int.parse(parsed.group(3)!);
    if (reps < 1 || reps > 20) return null;
    if (statedUnit == null && amount < _lightestBelievableTarget) return null;

    final wanted = parsed.group(4)!.trim().toLowerCase();
    final candidates = moves.where((move) {
      final words = move.name.toLowerCase().split(RegExp(r'[\s-]+'));
      return wanted.split(RegExp(r'[\s-]+')).every(words.contains);
    }).toList();
    final move =
        candidates.singleOrNull ??
        candidates.singleWhereOrNull((candidate) {
          final name = candidate.name.toLowerCase();
          return name == wanted ||
              name == 'barbell $wanted' ||
              name == 'back $wanted' ||
              name == 'barbell back $wanted';
        });
    if (move == null) return null;

    final unit = switch (statedUnit) {
      null => move.unit,
      'kg' => WeightUnit.kilograms,
      _ => WeightUnit.pounds,
    };
    final target = PerformedSet(
      weight: unit == WeightUnit.kilograms
          ? Weight.kilograms(amount)
          : Weight.pounds(amount),
      reps: reps,
    );
    final best = maxBy(
      move.points,
      (point) => point.estimatedStrengthKilograms,
    )!;
    return StrengthGoalProgress(
      goalTitle: goal.title,
      moveName: move.name,
      targetWeight: target.weight!,
      targetReps: reps,
      unit: unit,
      bestSet: best.bestSet,
      share: math.min(
        1,
        best.estimatedStrengthKilograms / target.estimatedStrengthKilograms!,
      ),
      reached: move.points.any(
        (point) =>
            point.bestSet.weight!.kilograms >=
                target.weight!.kilograms - 0.05 &&
            point.bestSet.reps! >= reps,
      ),
    );
  }
}

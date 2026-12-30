import 'package:collection/collection.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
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

/// Are the main lifts and kettlebell moves getting stronger?
class const StrengthAnswer({
  required super.verdict,
  required super.sentence,

  /// Most often trained first.
  required final List<StrengthMove> moves,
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
}

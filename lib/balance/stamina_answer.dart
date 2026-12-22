import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/models/cardio_type.dart';

/// Distance covered per heartbeat on one run: more is easier.
class const RunEasePoint({
  required final DateTime ranAt,
  required final double metersPerHeartbeat,
});

/// Is easy aerobic work holding up? Compares weekly Zone 2 minutes over the
/// last 4 finished weeks with the 4 before.
class const StaminaAnswer({
  required super.verdict,
  required super.sentence,

  /// The last 8 finished weeks and this one, oldest first, starting no earlier
  /// than the first cardio workout.
  required final List<ZoneTwoWeek> weeks,

  /// Runs of the last 8 weeks with heart rate and distance; empty without any.
  required final List<RunEasePoint> runEase,
  required final AnswerVerdict runEaseVerdict,
  required final int workoutsMissingHeartRate,
  final double? weeklyMinutesInLastFourWeeks,
  final double? weeklyMinutesInFourWeeksBefore,
}) extends ProgressAnswer {
  /// A change must be at least this many minutes a week, and a tenth.
  static const _smallestWeeklyMinuteChange = 10;
  static const _smallestEaseShareChange = 0.03;

  factory fromHistory(TrainingHistory history) {
    final currentWeek = TrainingHistory.weekStartOf(history.now);
    final firstCardio = history.cardioWorkouts.firstOrNull;
    final weeks = [
      for (var weeksBack = 8; weeksBack >= 0; weeksBack--)
        if (firstCardio != null &&
            !currentWeek
                .shiftedByDays(-7 * weeksBack)
                .isBefore(TrainingHistory.weekStartOf(firstCardio.startedAt)))
          ZoneTwoWeek.fromHistory(
            history,
            currentWeek.shiftedByDays(-7 * weeksBack),
          ),
    ];
    final recentStart = currentWeek.shiftedByDays(-28);
    final finished = weeks.where((week) => week.weekStart != currentWeek);
    final recent = finished
        .where((week) => !week.weekStart.isBefore(recentStart))
        .toList();
    final earlier = finished
        .where((week) => week.weekStart.isBefore(recentStart))
        .toList();
    final recentMean = _weeklyMean(recent);
    final earlierMean = _weeklyMean(earlier);
    final missing = weeks.map((week) => week.workoutsMissingHeartRate).sum;
    var verdict = _verdict(recent, earlier);
    // Minutes without heart rate only ever add to a week, so a change that
    // they could reverse is not one.
    final missingCouldReverse =
        verdict == AnswerVerdict.worse && _hasMissing(recent) ||
        verdict == AnswerVerdict.better && _hasMissing(earlier);
    if (missingCouldReverse) verdict = AnswerVerdict.notEnoughYet;

    final runEase = [
      for (final workout in history.cardioWorkouts)
        if ((workout.activityType == CardioType.outdoorRun ||
                workout.activityType == CardioType.indoorRun) &&
            workout.metersPerHeartbeat != null &&
            (history.isInLastFourWeeks(workout.startedAt) ||
                history.isInFourWeeksBefore(workout.startedAt)))
          RunEasePoint(
            ranAt: workout.startedAt,
            metersPerHeartbeat: workout.metersPerHeartbeat!,
          ),
    ];
    return StaminaAnswer(
      verdict: verdict,
      sentence: _sentence(
        verdict: verdict,
        recentMean: recentMean,
        missingCouldReverse: missingCouldReverse,
        weeks: weeks,
      ),
      weeks: weeks,
      runEase: runEase,
      runEaseVerdict: _easeVerdict(history, runEase),
      workoutsMissingHeartRate: missing,
      weeklyMinutesInLastFourWeeks: recentMean,
      weeklyMinutesInFourWeeksBefore: earlierMean,
    );
  }

  @override
  String get title => 'Stamina';

  static bool _hasMissing(List<ZoneTwoWeek> weeks) =>
      weeks.any((week) => week.workoutsMissingHeartRate > 0);

  static double? _weeklyMean(List<ZoneTwoWeek> weeks) {
    final known = weeks.map((week) => week.minutes).nonNulls.toList();
    return known.isEmpty ? null : known.sum / known.length;
  }

  static AnswerVerdict _verdict(
    List<ZoneTwoWeek> recent,
    List<ZoneTwoWeek> earlier,
  ) {
    bool tooFew(List<ZoneTwoWeek> weeks) =>
        weeks.where((week) => week.minutes != null).length <
        ProgressAnswer.fewestPointsPerWindow;
    if (tooFew(recent) || tooFew(earlier)) return AnswerVerdict.notEnoughYet;
    final before = _weeklyMean(earlier)!;
    final now = _weeklyMean(recent)!;
    if (before == 0 && now == 0) return AnswerVerdict.notEnoughYet;
    final change = now - before;
    if (change.abs() < _smallestWeeklyMinuteChange ||
        change.abs() < before / 10) {
      return AnswerVerdict.steady;
    }
    return change > 0 ? AnswerVerdict.better : AnswerVerdict.worse;
  }

  static String _sentence({
    required AnswerVerdict verdict,
    required double? recentMean,
    required bool missingCouldReverse,
    required List<ZoneTwoWeek> weeks,
  }) {
    const goal = ZoneTwoWeek.goalMinutes;
    if (verdict == AnswerVerdict.notEnoughYet) {
      if (weeks.isEmpty) return 'No cardio has been recorded yet.';
      if (missingCouldReverse || weeks.any((week) => week.minutes == null)) {
        return 'Some cardio has no heart rate, so the two months '
            'cannot be compared.';
      }
      if (weeks.every(
        (week) => week.minutes == 0 && week.workoutsMissingHeartRate == 0,
      )) {
        return 'No Zone 2 minutes in the last 8 weeks.';
      }
      return 'Not enough weeks of cardio yet to compare two months.';
    }
    final comparison = switch (verdict) {
      AnswerVerdict.better => 'up on',
      AnswerVerdict.worse => 'fewer than',
      _ => 'about the same as',
    };
    return 'About ${recentMean!.round()} Zone 2 minutes a week, $comparison '
        'the month before. The goal is $goal.';
  }

  static AnswerVerdict _easeVerdict(
    TrainingHistory history,
    List<RunEasePoint> runs,
  ) {
    final recent = [
      for (final run in runs)
        if (history.isInLastFourWeeks(run.ranAt)) run.metersPerHeartbeat,
    ];
    final earlier = [
      for (final run in runs)
        if (history.isInFourWeeksBefore(run.ranAt)) run.metersPerHeartbeat,
    ];
    if (recent.length < ProgressAnswer.fewestPointsPerWindow ||
        earlier.length < ProgressAnswer.fewestPointsPerWindow) {
      return AnswerVerdict.notEnoughYet;
    }
    final change = recent.average / earlier.average - 1;
    if (change.abs() < _smallestEaseShareChange) return AnswerVerdict.steady;
    return change > 0 ? AnswerVerdict.better : AnswerVerdict.worse;
  }
}

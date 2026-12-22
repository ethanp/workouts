import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/comfort_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/features/progress/answer_sparkline.dart';
import 'package:workouts/features/progress/strength_value_scale.dart';
import 'package:workouts/models/body_check_in.dart';

/// A sparkline and the line that says what it shows.
class const AnswerTrend({
  required final AnswerSparkline sparkline,
  required final String caption,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sparkline,
        ELayout.vSpace.xs,
        Text(caption, style: EText.caption.copyWith(color: EColors.textMuted)),
      ],
    );
  }
}

/// The small trend on each answer card; null where there is nothing to draw.
class const AnswerTrends(final TrainingHistory _history) {
  AnswerTrend? comfort() {
    final weeks = _history.comfort.weeks;
    if (weeks.isEmpty) return null;
    final notes = [
      if (weeks.any((week) => week.meanBurden == 0)) 'flat: nothing',
      if (weeks.any((week) => week.meanBurden == null)) '?: no check-in',
    ];
    return AnswerTrend(
      sparkline: AnswerSparkline.bars(
        weeks.map((week) => week.meanBurden).toList(),
        fullHeight: ComplaintSeverity.bad.burden.toDouble(),
      ),
      caption: [
        'Bothering you by week, full height is bad',
        ...notes,
      ].join(' · '),
    );
  }

  /// The best sets the sentence compares, and every session's between.
  AnswerTrend? strength() {
    final move = _history.strength.mainMove;
    if (move == null) return null;
    final weights = move.points
        .map((point) => point.bestSet.weight!.kilograms)
        .toList();
    final scale = scaleShowingStrengthChange(weights);
    const windowDays = 2 * TrainingHistory.comparisonWindowDays;
    final before = move.bestInFourWeeksBefore?.bestSet.label(move.unit);
    final lately = move.bestInLastFourWeeks?.bestSet.label(move.unit);
    return AnswerTrend(
      sparkline: AnswerSparkline.line(
        [
          for (final point in move.points)
            SparklinePoint(
              across: 1 - _history.daysAgo(point.performedAt) / windowDays,
              value: point.bestSet.weight!.kilograms,
            ),
        ],
        bottom: scale.min,
        top: scale.max,
      ),
      caption: before == null
          ? '${move.name} best set, last 4 weeks: $lately'
          : lately == null
          ? '${move.name} best set, 4 weeks before: $before'
          : '${move.name} best set by month: $before → $lately',
    );
  }

  /// Finished weeks only: a week still under way would read as a drop.
  AnswerTrend? stamina() {
    final currentWeek = TrainingHistory.weekStartOf(_history.now);
    final weeks = _history.stamina.weeks
        .where((week) => week.weekStart != currentWeek)
        .toList();
    // Eight empty bars say nothing the sentence does not.
    if (weeks.every((week) => week.minutes == 0)) return null;
    final missingNote = weeks.any((week) => week.minutes == null)
        ? ' · ?: no heart rate'
        : '';
    return AnswerTrend(
      sparkline: AnswerSparkline.bars(
        weeks.map((week) => week.minutes?.toDouble()).toList(),
        goal: ZoneTwoWeek.goalMinutes.toDouble(),
      ),
      caption:
          'Zone 2 by week · dashes: ${ZoneTwoWeek.goalMinutes} min$missingNote',
    );
  }

  /// Seconds on one leg, both sides averaged, over every self-check.
  AnswerTrend? movement() {
    final selfChecks = _history.selfChecks;
    if (selfChecks.length < 2) return null;
    final seconds = [
      for (final selfCheck in selfChecks)
        (selfCheck.leftLegBalanceSeconds + selfCheck.rightLegBalanceSeconds) /
            2,
    ];
    final previous = selfChecks[selfChecks.length - 2];
    final latest = selfChecks.last;
    final left =
        '${previous.leftLegBalanceSeconds} → '
        '${latest.leftLegBalanceSeconds} s';
    final right =
        '${previous.rightLegBalanceSeconds} → '
        '${latest.rightLegBalanceSeconds} s';
    return AnswerTrend(
      sparkline: AnswerSparkline.line(
        [
          for (final (index, value) in seconds.indexed)
            SparklinePoint(
              across: index / (seconds.length - 1),
              value: value,
            ),
        ],
        bottom: 0,
        top: seconds.max,
      ),
      caption: left == right
          ? 'One-leg balance $left a side'
          : 'Balance: left $left · right $right',
    );
  }
}

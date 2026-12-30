import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/same_type_workout_comparison.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

import 'cardio_detail_card.dart';
import 'stamina_by_workout_chart.dart';

/// How the workout compares with recent ones of the same type, and what its 7
/// days add up to. Nothing when neither is known.
class const CompareRecentCard({
  required final SameTypeWorkoutComparison comparison,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingHistory? history = ref.watch(trainingHistoryProvider).value;
    final weekTowardGoal = history == null
        ? null
        : _WeekTowardGoal(history: history, workout: comparison.thisWorkout);
    final showsWeek = weekTowardGoal?.week.points != null;
    if (!comparison.hasPeers && !showsWeek) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: ELayout.spaceMd),
      child: CardioDetailCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (comparison.hasPeers) ...[
              Text('Compare recent', style: EText.sectionTitle),
              ELayout.vSpace.sm,
              StaminaByWorkoutChart(comparison: comparison),
            ],
            if (comparison.hasPeers && showsWeek) ELayout.vSpace.lg,
            if (showsWeek) weekTowardGoal!,
          ],
        ),
      ),
    );
  }
}

/// The cardio points of 7 days against the goal, with this workout's part
/// brighter than the rest.
class const _WeekTowardGoal({
  required final TrainingHistory history,
  required final CardioWorkout workout,
}) extends StatelessWidget {
  static const _barHeight = 10.0;

  /// Shared by its part of the bar and the words that name it.
  static const _thisWorkoutColor = HrZonePalette.zone2;

  DateTime get _startedAt => workout.startedAt.toLocal();
  bool get _isInPastSevenDays => history.daysAgo(_startedAt) < 7;
  CardioPointsWeek get week => _isInPastSevenDays
      ? history.cardioPointsPastSevenDays
      : CardioPointsWeek.endingOn(history, _startedAt);

  @override
  Widget build(BuildContext context) {
    final int? weekPoints = week.points;
    if (weekPoints == null) return const SizedBox.shrink();
    final int ownPoints = workout.zoneTime.cardioPoints.clamp(0, weekPoints);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text:
                '${_isInPastSevenDays ? 'Past 7 days' : 'Week to ${_startedAt.month}/${_startedAt.day}'}: '
                '$weekPoints of ${CardioPointsWeek.goalPoints}p',
            children: [
              if (ownPoints > 0) ...[
                const TextSpan(text: ', '),
                TextSpan(
                  text: '${ownPoints}p from this workout',
                  style: const TextStyle(color: _thisWorkoutColor),
                ),
              ],
              if (week.workoutsMissingHeartRate > 0)
                TextSpan(
                  text: ', ${week.workoutsMissingHeartRate} without heart rate',
                ),
            ],
          ),
          style: EText.body.small.copyWith(color: EColors.textPrimary),
        ),
        ELayout.vSpace.xs,
        _bar(weekPoints: weekPoints, ownPoints: ownPoints),
      ],
    );
  }

  Widget _bar({required int weekPoints, required int ownPoints}) {
    final int otherPoints = weekPoints - ownPoints;
    final int pointsToGoal = CardioPointsWeek.goalPoints - weekPoints;
    return ClipRRect(
      borderRadius: BorderRadius.circular(ELayout.radiusSm),
      child: SizedBox(
        height: _barHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _part(otherPoints, _thisWorkoutColor.withValues(alpha: 0.4)),
            _part(ownPoints, _thisWorkoutColor),
            _part(pointsToGoal, EColors.surfaceRaised),
          ],
        ),
      ),
    );
  }

  Widget _part(int points, Color color) => points <= 0
      ? const SizedBox.shrink()
      : Expanded(
          flex: points,
          child: ColoredBox(color: color),
        );
}

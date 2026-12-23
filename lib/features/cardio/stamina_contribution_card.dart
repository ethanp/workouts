import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/stamina_contribution.dart';
import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/models/same_type_workout_comparison.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

import 'cardio_detail_card.dart';
import 'stamina_by_workout_chart.dart';

/// Answers why a finished cardio workout gets opened: did it do me any good?
/// Its minutes and their effort, how that compares with other workouts of the
/// same type, and what its 7 days add up to.
class const StaminaContributionCard({
  required final SameTypeWorkoutComparison comparison,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingHistory? history = ref.watch(trainingHistoryProvider).value;
    final contribution = StaminaContribution(comparison.thisWorkout);
    return CardioDetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(contribution.headline, style: EText.sectionTitle),
          ELayout.vSpace.xs,
          Text(contribution.explanation, style: EText.caption),
          if (comparison.hasPeers) ...[
            ELayout.vSpace.lg,
            StaminaByWorkoutChart(comparison: comparison),
          ],
          if (history != null) ...[
            ELayout.vSpace.lg,
            _WeekTowardGoal(history: history, contribution: contribution),
          ],
        ],
      ),
    );
  }
}

/// The Zone 2 minutes of 7 days against the goal, with this workout's part
/// brighter than the rest.
class const _WeekTowardGoal({
  required final TrainingHistory history,
  required final StaminaContribution contribution,
}) extends StatelessWidget {
  static const _barHeight = 10.0;

  @override
  Widget build(BuildContext context) {
    final startedAt = contribution.workout.startedAt;
    final isInPastSevenDays = history.daysAgo(startedAt) < 7;
    final week = isInPastSevenDays
        ? history.zoneTwoPastSevenDays
        : ZoneTwoWeek.endingOn(history, startedAt);
    final int? weekMinutes = week.minutes;
    // Unknown only when no workout in those days had heart rate, this one
    // included, and the headline already says so.
    if (weekMinutes == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${isInPastSevenDays ? 'Past 7 days' : '7 days up to then'}: ${week.label}',
          style: EText.body.small.copyWith(color: EColors.textPrimary),
        ),
        ELayout.vSpace.xs,
        _bar(weekMinutes),
      ],
    );
  }

  Widget _bar(int weekMinutes) {
    final int ownMinutes = contribution
        .workout
        .zoneTime
        .zoneTwoEquivalentMinutes
        .clamp(0, weekMinutes);
    final int otherMinutes = weekMinutes - ownMinutes;
    final int minutesToGoal = ZoneTwoWeek.goalMinutes - weekMinutes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(ELayout.radiusSm),
      child: SizedBox(
        height: _barHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _part(otherMinutes, HrZonePalette.zone2.withValues(alpha: 0.4)),
            _part(ownMinutes, HrZonePalette.zone2),
            _part(minutesToGoal, EColors.surfaceRaised),
          ],
        ),
      ),
    );
  }

  Widget _part(int minutes, Color color) => minutes <= 0
      ? const SizedBox.shrink()
      : Expanded(
          flex: minutes,
          child: ColoredBox(color: color),
        );
}

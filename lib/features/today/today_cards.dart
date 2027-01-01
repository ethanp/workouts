import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/cardio_points_week.dart';

class const WelcomeBack(final ReturnAfterGap gap) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      // Sets the greeting apart from the question that follows it.
      padding: const EdgeInsets.only(bottom: ELayout.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Welcome back', style: EText.sectionTitle),
          ELayout.vSpace.xs,
          Text(gap.sentence, style: EText.body.small),
        ],
      ),
    );
  }
}

class const CardioPointsCard(final CardioPointsWeek week)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ECard(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Past 7 days', style: EText.caption),
          Text(week.label, style: EText.label.medium),
          if (week.points case final points?) ...[
            ELayout.vSpace.sm,
            ClipRRect(
              borderRadius: ELayout.borderRadiusSm,
              child: LinearProgressIndicator(
                value: (points / CardioPointsWeek.goalPoints).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: EColors.surfaceRaised,
                color: EColors.success,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class const DoneForTodayCard() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ECard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, color: EColors.success),
          ELayout.hSpace.md,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Done for today', style: EText.sectionTitle),
                ELayout.vSpace.xs,
                Text(
                  'Any cardio is recorded by the Watch.',
                  style: EText.body.small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

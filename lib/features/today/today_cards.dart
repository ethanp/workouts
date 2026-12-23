import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/features/today/today_state.dart';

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

class const ZoneTwoCard(final ZoneTwoWeek week) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ECard(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Past 7 days', style: EText.caption),
          Text(week.label, style: EText.label.medium),
          if (week.minutes case final minutes?) ...[
            ELayout.vSpace.sm,
            ClipRRect(
              borderRadius: ELayout.borderRadiusSm,
              child: LinearProgressIndicator(
                value: (minutes / ZoneTwoWeek.goalMinutes).clamp(0.0, 1.0),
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

class const ResumeSessionCard({
  required final TodayInProgress today,
  required final VoidCallback onResumed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final int loggedSets = today.session.blocks.fold(
      0,
      (count, block) => count + block.logs.length,
    );
    return ECard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            today.session.isPaused ? 'Session paused' : 'Session in progress',
            style: EText.caption,
          ),
          Text(today.name ?? 'Session', style: EText.title),
          ELayout.vSpace.xs,
          Text(
            '$loggedSets ${loggedSets == 1 ? 'set' : 'sets'} logged',
            style: EText.body.small,
          ),
          ELayout.vSpace.lg,
          FilledButton.icon(
            onPressed: onResumed,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Resume'),
          ),
        ],
      ),
    );
  }
}

/// Opens the check-in, showing quietly what the latest one said is bothering.
class const BotheringEntry({
  required final TrainingHistory history,
  required final VoidCallback onActivated,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final latest = history.checkIns.lastOrNull;
    return ECard(
      kind: ESurfaceKind.row,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      onActivated: onActivated,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Anything bothering you?', style: EText.label.medium),
                if (latest != null)
                  for (final complaint in latest.complaints)
                    Text(
                      '${complaint.label}: ${complaint.severity.name}, '
                      'from ${_day(latest.recordedAt)}',
                      style: EText.body.small.muted,
                    ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: EColors.textMuted),
        ],
      ),
    );
  }

  String _day(DateTime recordedAt) => switch (history.daysAgo(recordedAt)) {
    0 => 'today',
    1 => 'yesterday',
    _ => recordedAt.toLocal().mdyy,
  };
}

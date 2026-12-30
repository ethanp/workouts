import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/features/running/run_in_apple_workout.dart';
import 'package:workouts/services/apple_workout_app.dart';

/// Today's walk-jog and how to run it, or why to leave running for another day.
class const RunPlanCard(final RunPlan plan) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => ECard(
    padding: const EdgeInsets.all(ELayout.spaceMd),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (plan) {
        final RunAnotherDay another => [
          Text(another.title, style: EText.label.medium),
          Text(plan.reason, style: EText.body.small.muted),
        ],
        WalkJogToday(:final walkJog) => [
          Text(
            'If you run today · ${walkJog.totalSeconds ~/ 60} min',
            style: EText.caption,
          ),
          Text(walkJog.label, style: EText.label.medium),
          Text(plan.reason, style: EText.body.small.muted),
          ELayout.vSpace.sm,
          _cue('Walks', '5 min before the first jog and 5 min at the end.'),
          _cue('Pace', WalkJog.paceCue),
          _cue('Steps', WalkJog.stepsCue),
          _cue('Ground', WalkJog.groundCue),
          _cue('Stop', WalkJog.stopCue),
          ?_onWatch(ref),
        ],
      },
    ),
  );

  Widget? _onWatch(WidgetRef ref) =>
      switch (ref.watch(runInAppleWorkoutProvider)) {
        AppleWorkoutAccess.allowed => _cue(
          'Watch',
          'Ready in Apple’s Workout app. Start it there.',
        ),
        AppleWorkoutAccess.notAsked => _row(
          'Watch',
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: EText.body.small,
              ),
              onPressed: ref.read(runInAppleWorkoutProvider.notifier).allow,
              child: const Text('Put runs in Apple’s Workout app'),
            ),
          ),
        ),
        AppleWorkoutAccess.denied => _cue(
          'Watch',
          'Workouts is not allowed to add runs to Apple’s Workout app. '
              'You can allow it in Settings on the iPhone.',
        ),
        AppleWorkoutAccess.unavailable || null => null,
      };

  Widget _cue(String name, String cue) =>
      _row(name, Text(cue, style: EText.body.small));

  Widget _row(String name, Widget content) => Padding(
    padding: const EdgeInsets.only(top: ELayout.spaceXs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 72, child: Text(name, style: EText.body.small.muted)),
        Expanded(child: content),
      ],
    ),
  );
}

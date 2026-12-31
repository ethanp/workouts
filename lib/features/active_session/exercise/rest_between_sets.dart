import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/rest_purpose.dart';
import 'package:workouts/features/active_session/exercise/set_rail.dart';
import 'package:workouts/features/active_session/exercise/timer_reading.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';

/// The step from the set just logged to the next one: rest counting down, then
/// an invitation to go on. Only a joining line when there is no rest to show.
class const RestBetweenSets({
  required final ExerciseSetPlanContext plan,

  /// Null for an exercise with no timer.
  required final ExerciseCountdown? countdown,
  required final bool isNextRecommended,
  required final int? nextSetReps,
}) extends StatelessWidget {
  /// The same for resting and ready, so the Log button below does not move
  /// just as rest runs out.
  static const _minimumHeight = 92.0;
  static const _longestRestWorthShowing = Duration(hours: 1);

  @override
  Widget build(BuildContext context) {
    final ExerciseCountdown? timer = countdown;
    if (timer == null || plan.restDuration <= Duration.zero) {
      return const SetRail();
    }
    if (timer.isResting) {
      return SetRail(
        fractionFilled: timer.fractionElapsed,
        child: _step(_resting(timer)),
      );
    }
    final bool isUpNext =
        isNextRecommended || timer.phase == TimerPhase.complete;
    if (timer.isTimingSet || !isUpNext) return const SetRail();
    return SetRail(child: _step(_ready()));
  }

  Widget _step(List<Widget> children) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: _minimumHeight),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  List<Widget> _resting(ExerciseCountdown timer) => [
    SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ELayout.spaceSm,
        runSpacing: ELayout.spaceXs,
        children: [
          TimerReading(
            time: timer.remaining ?? Duration.zero,
            caption: 'of ${timer.length.formattedMinutesSeconds}',
          ),
          Wrap(
            spacing: ELayout.spaceSm,
            children: [
              if (!timer.isPaused)
                TimerButton(
                  label: '+30 s',
                  onPressed: () =>
                      timer.onTimeAdded(const Duration(seconds: 30)),
                )
              else if (!timer.isHeldBySessionPause)
                TimerButton(label: 'Resume', onPressed: timer.onResumed),
              TimerButton(label: 'Skip', onPressed: timer.onSkipped),
            ],
          ),
        ],
      ),
    ),
    ELayout.vSpace.xs,
    Text(
      RestPurpose(plan, nextSetReps: nextSetReps).sentence,
      style: EText.caption,
    ),
  ];

  List<Widget> _ready() {
    final DateTime? restStartedAt = plan.restStartedAt;
    final Duration? rested = restStartedAt == null
        ? null
        : clock.now().difference(restStartedAt);
    return [
      Text('Ready when you are', style: EText.sectionTitle),
      if (rested != null && rested < _longestRestWorthShowing) ...[
        ELayout.vSpace.xs,
        Text(
          'rested ${rested.formattedMinutesSeconds}',
          style: EText.caption.muted.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ];
  }
}

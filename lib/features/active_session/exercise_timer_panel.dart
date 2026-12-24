import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/timer_reading.dart';

enum TimerPhase() {
  idle,
  setup,

  /// The setup countdown ran out on a set with no timed work (a barbell lift):
  /// the user is doing the set now and logs it when done.
  go,
  work,
  rest,
  complete,
}

/// An exercise's timer as its card shows it, and what the user can do to it.
class const ExerciseCountdown({
  required final TimerPhase phase,

  /// Null unless a phase is running or paused.
  required final Duration? remaining,

  /// The whole running phase, time added to it included.
  required final Duration length,
  required final bool isPaused,
  required final VoidCallback onStarted,
  required final VoidCallback onPaused,
  required final VoidCallback onResumed,
  required final VoidCallback onReset,

  /// Ends rest or getting ready now. Does nothing during a hold.
  required final VoidCallback onSkipped,
  required final ValueChanged<Duration> onTimeAdded,
}) {
  bool get isResting => phase == TimerPhase.rest;

  bool get isTimingSet =>
      phase == TimerPhase.setup ||
      phase == TimerPhase.go ||
      phase == TimerPhase.work;

  double get fractionElapsed {
    final Duration? left = remaining;
    if (left == null || length <= Duration.zero) return 1;
    return (1 - left.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);
  }
}

/// The timer of one timed set, shown under that set: getting ready, then the
/// hold itself. Rest is drawn between the sets instead.
class const ExerciseTimerPanel({
  required final ExerciseCountdown countdown,

  /// Length of the hold, shown before it starts.
  required final Duration plannedWork,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ELayout.spaceSm,
        runSpacing: ELayout.spaceXs,
        children: [
          _reading(),
          Wrap(spacing: ELayout.spaceSm, children: _controls()),
        ],
      ),
      ELayout.vSpace.sm,
      _elapsedBar(),
    ],
  );

  Widget _reading() => switch (countdown.phase) {
    TimerPhase.setup => TimerReading(
      time: countdown.remaining ?? Duration.zero,
      caption: 'get ready',
    ),
    TimerPhase.work => TimerReading(
      time: countdown.remaining ?? Duration.zero,
      caption: 'of ${countdown.length.formattedMinutesSeconds}',
    ),
    TimerPhase.go => Text('Go', style: TimerReading.timeStyle),
    TimerPhase.idle || TimerPhase.rest || TimerPhase.complete => TimerReading(
      time: plannedWork,
      caption: 'timer',
      isWaiting: true,
    ),
  };

  List<Widget> _controls() {
    if (countdown.phase == TimerPhase.go) return const [];
    if (!countdown.isTimingSet) {
      return [TimerButton(label: 'Start', onPressed: countdown.onStarted)];
    }
    if (countdown.isPaused) {
      return [
        TimerButton(label: 'Reset', onPressed: countdown.onReset),
        TimerButton(label: 'Resume', onPressed: countdown.onResumed),
      ];
    }
    return [
      TimerButton(label: 'Pause', onPressed: countdown.onPaused),
      if (countdown.phase == TimerPhase.setup)
        TimerButton(label: 'Skip', onPressed: countdown.onSkipped),
    ];
  }

  Widget _elapsedBar() => ClipRRect(
    borderRadius: ELayout.borderRadiusPill,
    child: LinearProgressIndicator(
      value: countdown.isTimingSet ? countdown.fractionElapsed : 0,
      minHeight: 4,
      backgroundColor: EColors.surfaceRaised,
      color: EColors.accent,
    ),
  );
}

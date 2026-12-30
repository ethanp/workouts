import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// Logs the next set, and says what it will save.
class const LogSetButton({
  required final ExerciseSetPlanContext plan,
  required final SetLogInput input,

  /// Whether logging is the thing to do now. Quieter otherwise, as during
  /// rest, but it works all the same.
  required final bool isProminent,
  required final VoidCallback onLogSet,
}) extends StatelessWidget {
  static const _height = 48.0;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      backgroundColor: isProminent ? EColors.accent : EColors.accentSoft,
      foregroundColor: EColors.textPrimary,
      minimumSize: const Size(double.infinity, _height),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: const BorderSide(color: EColors.accent),
      shape: const RoundedRectangleBorder(borderRadius: ELayout.borderRadiusSm),
    ),
    onPressed: onLogSet,
    // One line at any text size, so the button never changes height.
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(_label)),
  );

  /// "Log 5 x 50 lb", "Log side 2, 12 reps", "Log extra set, 45s".
  String get _label {
    final String which = [
      if (plan.isFullyLogged) 'extra set',
      if (plan.exercise.sidedness == Sidedness.oneSideAtATime)
        'side ${plan.currentSideOfPair}',
    ].join(', ');
    final String what = _whatIsSaved;
    if (which.isEmpty && what.isEmpty) return 'Log set';
    return 'Log ${[which, what].where((part) => part.isNotEmpty).join(', ')}';
  }

  String get _whatIsSaved {
    final int? reps = input.reps;
    final Weight? load = input.weight.load;
    if (reps != null && load != null) {
      return '$reps x ${load.spacedLabel(plan.exercise.weightUnit)}';
    }
    return [
      if (reps != null) reps == 1 ? '1 rep' : '$reps reps',
      if (load != null) load.spacedLabel(plan.exercise.weightUnit),
      ?input.duration?.formattedMinutesOrSeconds,
    ].join(', ');
  }
}

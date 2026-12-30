import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

class const SessionSetLogRow({
  required final WorkoutExercise exercise,
  required final int setIndex,
  final SessionSetLog? log,
  final bool isNext = false,

  /// The next set's numbers when they are shown right below this row, which
  /// then says only what they do not.
  final SetLogInput? nextSetInput,

  /// Offers Undo beside the logged values.
  final VoidCallback? onUndone,
}) extends StatelessWidget {
  static const _verticalPadding = EdgeInsets.symmetric(
    vertical: ELayout.spaceXs,
  );

  @override
  Widget build(BuildContext context) {
    final PlannedSet? plannedSet = exercise.plannedSetForLogIndex(setIndex);
    return SizedBox(width: double.infinity, child: _labelAndValues(plannedSet));
  }

  /// Label and values share a line when both fit at their natural widths;
  /// otherwise the values move to their own line. Neither truncates.
  Widget _labelAndValues(PlannedSet? plannedSet) {
    final String? missedTarget = _missedTarget(plannedSet);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: ELayout.spaceSm,
      children: [
        Padding(
          padding: _verticalPadding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _statusIcon(),
              ELayout.hSpace.xs,
              Flexible(
                child: _caption(
                  _setLabel(plannedSet),
                  color: _textColor,
                  weight: isNext ? EText.emphasisWeight : null,
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onUndone != null) _undo(),
            Flexible(
              child: Padding(
                padding: _verticalPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _caption(_values(plannedSet), color: _textColor),
                    if (missedTarget != null)
                      _caption(missedTarget, color: EColors.textMuted),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Fills the row's height without adding to it, so the rows below stay put
  /// when Undo moves to the next set.
  Widget _undo() => InkWell(
    borderRadius: ELayout.borderRadiusSm,
    onTap: onUndone,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceMd,
        vertical: ELayout.spaceXs,
      ),
      child: _caption(
        'Undo',
        color: EColors.accentGlow,
        weight: EText.emphasisWeight,
      ),
    ),
  );

  Widget _statusIcon() {
    final (IconData icon, Color color, String label) = switch ((log, isNext)) {
      (SessionSetLog(), _) => (
        Icons.check_circle_outline,
        EColors.success,
        'Logged',
      ),
      (null, true) => (Icons.radio_button_checked, EColors.accent, 'Next'),
      _ => (Icons.radio_button_unchecked, EColors.textMuted, 'Planned'),
    };
    return Tooltip(
      message: label,
      child: Icon(icon, size: 16, color: color),
    );
  }

  /// Sets still to come recede behind the logged ones and the next one.
  Color get _textColor {
    if (isNext) return EColors.textPrimary;
    return log == null ? EColors.textMuted : EColors.textSecondary;
  }

  Widget _caption(String value, {required Color color, FontWeight? weight}) =>
      Text(
        value,
        style: EText.caption.copyWith(color: color, fontWeight: weight),
      );

  String _setLabel(PlannedSet? plannedSet) {
    final bool extra = setIndex >= exercise.effectiveTargetSets;
    final int index = extra
        ? setIndex - exercise.effectiveTargetSets
        : setIndex;
    final int setNumber = index ~/ exercise.sidedness.logsPerSet + 1;
    return [
      '${extra ? 'Extra' : 'Set'} $setNumber',
      if (exercise.sidedness == Sidedness.oneSideAtATime)
        'Side ${index % exercise.sidedness.logsPerSet + 1}',
      if (!extra) plannedSet?.isWarmup == true ? 'Warmup' : 'Working',
    ].join(' · ');
  }

  /// What was logged, or the target while the set is still unlogged.
  String _values(PlannedSet? plannedSet) {
    final entry = log;
    if (entry == null) {
      final String target = _joinedValues(
        reps: plannedSet?.reps,
        weight: plannedSet?.weight,
        duration: plannedSet?.duration,
      );
      final String intensity = plannedSet?.targetIntensity ?? '';
      if (!isNext) return target;
      final SetLogInput? shownBelow = nextSetInput;
      final bool repeatsPlan =
          shownBelow != null &&
          (plannedSet == null ||
              target ==
                  _joinedValues(
                    reps: plannedSet.reps == null ? null : shownBelow.reps,
                    weight: plannedSet.weight.load == null
                        ? null
                        : shownBelow.weight,
                    duration: plannedSet.duration == null
                        ? null
                        : shownBelow.duration,
                  ));
      return [
        if (shownBelow == null) target else if (!repeatsPlan) 'planned $target',
        if (intensity.isNotEmpty) intensity,
      ].join(' · ');
    }
    return _joinedValues(
      reps: entry.reps,
      weight: entry.weight,
      duration: entry.duration,
      unitRemaining: entry.unitRemaining,
    );
  }

  /// The target, only for a logged set that differs from it.
  String? _missedTarget(PlannedSet? plannedSet) {
    final entry = log;
    if (entry == null || plannedSet == null) return null;
    if (plannedSet.reps == null &&
        plannedSet.weight.load == null &&
        plannedSet.duration == null) {
      return null;
    }
    if (entry.reps == plannedSet.reps &&
        entry.weight.load == plannedSet.weight.load &&
        entry.duration == plannedSet.duration) {
      return null;
    }
    return 'planned ${_joinedValues(reps: plannedSet.reps, weight: plannedSet.weight, duration: plannedSet.duration)}';
  }

  String _joinedValues({
    int? reps,
    Weight? weight,
    Duration? duration,
    int? unitRemaining,
  }) {
    final List<String> values = exercise.setValueLabels(
      reps: reps,
      weight: weight,
      duration: duration,
      unitRemaining: unitRemaining,
    );
    return values.isEmpty ? '—' : values.join(' · ');
  }
}

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

class const SessionSetLogRow({
  required final WorkoutExercise exercise,
  required final int setIndex,
  final SessionSetLog? log,
  final bool isNext = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final PlannedSet? plannedSet = exercise.plannedSetForLogIndex(setIndex);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
      child: SizedBox(
        width: double.infinity,
        child: _labelAndValues(plannedSet),
      ),
    );
  }

  /// Label and values share a line when both fit at their natural widths;
  /// otherwise the values move to their own line. Neither truncates.
  Widget _labelAndValues(PlannedSet? plannedSet) {
    final String? missedTarget = _missedTarget(plannedSet);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: ELayout.spaceSm,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _statusIcon(),
            ELayout.hSpace.xs,
            Flexible(child: _caption(_setLabel(plannedSet))),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _caption(_values(plannedSet)),
            if (missedTarget != null)
              _caption(missedTarget, color: EColors.textMuted),
          ],
        ),
      ],
    );
  }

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

  Widget _caption(String value, {Color color = EColors.textSecondary}) =>
      Text(value, style: EText.caption.copyWith(color: color));

  String _setLabel(PlannedSet? plannedSet) {
    final bool extra = setIndex >= exercise.effectiveTargetSets;
    final int index = extra
        ? setIndex - exercise.effectiveTargetSets
        : setIndex;
    final int setNumber = index ~/ exercise.sidesPerSet + 1;
    return [
      '${extra ? 'Extra' : 'Set'} $setNumber',
      if (exercise.isUnilateral) 'Side ${index % exercise.sidesPerSet + 1}',
      if (!extra) plannedSet?.isWarmup == true ? 'Warmup' : 'Working',
    ].join(' · ');
  }

  /// What was logged, or the target while the set is still unlogged.
  String _values(PlannedSet? plannedSet) {
    final entry = log;
    if (entry == null) {
      return _joinedValues(
        reps: plannedSet?.reps,
        weight: plannedSet?.weight,
        duration: plannedSet?.duration,
      );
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
    final List<String> values = [
      if (reps != null) '$reps reps',
      if (weight.load case final load?) load.formatFor(exercise),
      if (duration != null) duration.formattedMinutesOrSeconds,
      if (unitRemaining != null) '$unitRemaining left in tank',
    ];
    return values.isEmpty ? '—' : values.join(' · ');
  }
}

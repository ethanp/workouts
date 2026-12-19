import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/session.dart';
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
    final String label = _setLabel(plannedSet);
    final String details = _details(plannedSet);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
      child: Row(
        children: [
          _statusIcon(),
          ELayout.hSpace.xs,
          Expanded(flex: 3, child: _cell(label)),
          ELayout.hSpace.sm,
          Expanded(flex: 2, child: _cell(details, align: TextAlign.end)),
        ],
      ),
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

  Widget _cell(String value, {TextAlign? align}) => Tooltip(
    message: value,
    child: Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: EText.caption.copyWith(color: EColors.textSecondary),
    ),
  );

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

  String _details(PlannedSet? plannedSet) {
    final entry = log;
    final List<String> target = [
      if (plannedSet?.reps case final int reps) '$reps reps',
      if (plannedSet?.weight case final weight?) weight.formatFor(exercise),
      if (plannedSet?.duration case final Duration duration)
        duration.formattedMinutesOrSeconds,
    ];
    if (entry == null) return target.isEmpty ? '—' : target.join(' · ');

    final List<String> recorded = [
      if (entry.weight case final weight?) weight.formatFor(exercise),
      if (entry.reps case final int reps) '$reps reps',
      if (entry.duration case final Duration duration)
        duration.formattedMinutesOrSeconds,
      if (entry.unitRemaining case final int remaining)
        '$remaining left in tank',
    ];
    if (target.isNotEmpty &&
        (entry.reps != plannedSet?.reps ||
            entry.weight != plannedSet?.weight ||
            entry.duration != plannedSet?.duration)) {
      recorded.add('planned ${target.join(' @ ')}');
    }
    return recorded.isEmpty ? '—' : recorded.join(' · ');
  }
}

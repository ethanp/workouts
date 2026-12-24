import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise/set_value_line.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The next set's reps, weight and time, one line each.
class const CurrentSetEditor({
  super.key,
  required final WorkoutExercise exercise,
  required final SetLogInput input,
  required final ValueChanged<SetLogInput> onChanged,
}) extends StatelessWidget {
  static const _secondsStep = 5;

  @override
  Widget build(BuildContext context) {
    final List<Widget> lines = [
      if (exercise.setMetrics.tracksReps) _repsLine(),
      if (exercise.supportsAddedWeight) _weightLine(),
      if (exercise.setMetrics.tracksDuration) _timeLine(),
    ];
    return Column(
      children: [
        for (final (index, line) in lines.indexed) ...[
          if (index > 0)
            const Divider(height: 1, thickness: 1, color: EColors.border),
          line,
        ],
      ],
    );
  }

  Widget _repsLine() {
    final int reps = input.reps ?? 0;
    return SetValueLine(
      key: const ValueKey('reps'),
      number: '${input.reps ?? ''}',
      unit: reps == 1 ? 'rep' : 'reps',
      subject: 'reps',
      keyboardType: TextInputType.number,
      onTyped: (text) => onChanged(input.withReps(int.tryParse(text))),
      onLess: () => onChanged(input.withReps(reps > 0 ? reps - 1 : 0)),
      onMore: () => onChanged(input.withReps(reps + 1)),
    );
  }

  Widget _weightLine() {
    final Weight? weight = input.weight;
    final Weight from = weight ?? const Weight.kilograms(0);
    final WeightUnit unit = exercise.weightUnit;
    final WeightStep step = exercise.weightStep;
    return SetValueLine(
      key: const ValueKey('weight'),
      number: weight?.inputValue(unit) ?? '',
      // The number printed on the equipment, when it is in the other unit.
      unit: step.unit == unit || weight.load == null
          ? unit.label
          : '${unit.label} · ${from.spacedLabel(step.unit)}',
      subject: 'weight',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onTyped: (text) =>
          onChanged(input.withWeight(exercise.weightFromInput(text))),
      onLess: () => onChanged(input.withWeight(step.below(from))),
      onMore: () => onChanged(input.withWeight(step.above(from))),
    );
  }

  Widget _timeLine() {
    final int seconds = input.duration?.inSeconds ?? 0;
    void changeTo(int? seconds) => onChanged(
      input.withDuration(seconds == null ? null : Duration(seconds: seconds)),
    );
    return SetValueLine(
      key: const ValueKey('time'),
      number: '${input.duration?.inSeconds ?? ''}',
      unit: 'seconds',
      subject: 'time',
      keyboardType: TextInputType.number,
      onTyped: (text) => changeTo(int.tryParse(text)),
      onLess: () =>
          changeTo(seconds > _secondsStep ? seconds - _secondsStep : 0),
      onMore: () => changeTo(seconds + _secondsStep),
    );
  }
}

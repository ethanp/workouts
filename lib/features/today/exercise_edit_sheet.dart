import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// What the person chose to do with one exercise of the draft.
sealed class const ExerciseEdit();

class const NumbersChosen(final ExerciseNumbers numbers) extends ExerciseEdit;

class const SwapAsked() extends ExerciseEdit;

class const MoveAsked({required final bool up}) extends ExerciseEdit;

class const RemovalAsked() extends ExerciseEdit;

class const ChangeSaid(final String words) extends ExerciseEdit;

/// One exercise of the draft, for keeping, changing or swapping it. Closes
/// with the [ExerciseEdit] chosen, or null.
class const ExerciseEditSheet({
  required final WorkoutExercise exercise,
  final MainLift? lift,
  required final bool canMoveUp,
  required final bool canMoveDown,
  required final bool canRemove,
}) extends StatefulWidget {
  @override
  State<ExerciseEditSheet> createState() => _ExerciseEditSheetState();
}

class _ExerciseEditSheetState() extends State<ExerciseEditSheet> {
  late final ExerciseNumbers _before = ExerciseNumbers.of(widget.exercise);
  late final _sets = TextEditingController(text: '${_before.sets}');
  late final _reps = TextEditingController(text: '${_before.reps ?? ''}');
  late final _seconds = TextEditingController(text: '${_before.seconds ?? ''}');
  late final _weight = TextEditingController(
    text: _before.weight?.inputValue(widget.exercise.weightUnit) ?? '',
  );
  late final _rest = TextEditingController(text: '${_before.restSeconds}');
  final _words = TextEditingController();

  @override
  void dispose() {
    for (final controller in [_sets, _reps, _seconds, _weight, _rest, _words]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // The theme leaves sheets transparent, so each draws its own surface.
      decoration: const BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ELayout.radiusXl),
        ),
      ),
      child: EPageScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ELayout.spaceSm,
          children: [
            _heading(),
            _countRow('Sets', _sets, step: 1),
            if (_before.reps != null) _countRow('Reps', _reps, step: 1),
            if (_before.seconds != null)
              _countRow('Seconds', _seconds, step: 5),
            if (_before.weight != null || widget.exercise.supportsAddedWeight)
              _numberRow(
                'Weight, ${widget.exercise.weightUnit.label}',
                _weight,
                onLess: () => _moveWeight(widget.exercise.weightStep.below),
                onMore: () => _moveWeight(widget.exercise.weightStep.above),
              ),
            _countRow('Rest, seconds', _rest, step: 15),
            FilledButton(onPressed: _keepNumbers, child: const Text('Done')),
            _rowActions(),
            _changeInWords(),
          ],
        ),
      ),
    );
  }

  Widget _heading() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.exercise.name, style: EText.title),
      if (widget.lift case final lift?)
        Text(
          [lift.comparison, ?lift.why].join(' '),
          style: EText.body.small.secondary,
        ),
      for (final cue in widget.exercise.cues)
        Text(cue, style: EText.body.small.muted),
    ],
  );

  Widget _countRow(
    String label,
    TextEditingController controller, {
    required int step,
  }) => _numberRow(
    label,
    controller,
    onLess: () => _stepped(controller, -step),
    onMore: () => _stepped(controller, step),
  );

  Widget _numberRow(
    String label,
    TextEditingController controller, {
    required VoidCallback onLess,
    required VoidCallback onMore,
  }) => Row(
    children: [
      Expanded(child: Text(label, style: EText.body.medium)),
      IconButton(
        tooltip: 'Less',
        onPressed: onLess,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      SizedBox(
        width: 72,
        child: TextField(
          controller: controller,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: EText.body.medium,
          decoration: const InputDecoration(isDense: true),
        ),
      ),
      IconButton(
        tooltip: 'More',
        onPressed: onMore,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );

  void _moveWeight(Weight Function(Weight from) nextWeight) {
    final Weight from =
        widget.exercise.weightFromInput(_weight.text) ??
        const Weight.kilograms(0);
    _weight.text = nextWeight(from).inputValue(widget.exercise.weightUnit);
  }

  void _stepped(TextEditingController controller, int by) {
    final int next = (int.tryParse(controller.text) ?? 0) + by;
    controller.text = '${next < 0 ? 0 : next}';
  }

  Widget _rowActions() => Row(
    children: [
      _action(Icons.swap_horiz, 'Swap', const SwapAsked()),
      _action(
        Icons.arrow_upward,
        'Up',
        widget.canMoveUp ? const MoveAsked(up: true) : null,
      ),
      _action(
        Icons.arrow_downward,
        'Down',
        widget.canMoveDown ? const MoveAsked(up: false) : null,
      ),
      _action(
        Icons.delete_outline,
        'Remove',
        widget.canRemove ? const RemovalAsked() : null,
      ),
    ],
  );

  Widget _action(IconData icon, String label, ExerciseEdit? edit) => Expanded(
    child: TextButton(
      onPressed: edit == null ? null : () => Navigator.of(context).pop(edit),
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 18), Text(label)],
      ),
    ),
  );

  Widget _changeInWords() => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _words,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _sayChange(),
          style: EText.body.medium,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'What should change?',
            hintStyle: EText.body.medium.muted,
          ),
        ),
      ),
      ELayout.hSpace.sm,
      ValueListenableBuilder(
        valueListenable: _words,
        builder: (context, value, _) => OutlinedButton(
          onPressed: value.text.trim().isEmpty ? null : _sayChange,
          child: const Text('Update'),
        ),
      ),
    ],
  );

  void _sayChange() {
    if (_words.text.trim().isEmpty) return;
    Navigator.of(context).pop(ChangeSaid(_words.text.trim()));
  }

  void _keepNumbers() {
    final sets = int.tryParse(_sets.text);
    Navigator.of(context).pop(
      NumbersChosen(
        ExerciseNumbers(
          sets: sets == null || sets < 1 ? _before.sets : sets,
          reps: int.tryParse(_reps.text) ?? _before.reps,
          seconds: int.tryParse(_seconds.text) ?? _before.seconds,
          // Untouched text must not round the stored weight.
          weight:
              _weight.text ==
                  (_before.weight?.inputValue(widget.exercise.weightUnit) ?? '')
              ? _before.weight
              : widget.exercise.weightFromInput(_weight.text),
          restSeconds: int.tryParse(_rest.text) ?? _before.restSeconds,
        ),
      ),
    );
  }
}

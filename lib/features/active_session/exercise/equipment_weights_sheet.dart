import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// Asks how far apart the weights are on an exercise's equipment, and which
/// unit to show them in.
class const EquipmentWeightsSheet({required final WorkoutExercise exercise})
    extends StatefulWidget {
  /// Null when closed without saving.
  static Future<EquipmentWeights?> show(
    BuildContext context,
    WorkoutExercise exercise,
  ) => showModalBottomSheet<EquipmentWeights>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EColors.backgroundLift,
    builder: (_) => EquipmentWeightsSheet(exercise: exercise),
  );

  @override
  State<EquipmentWeightsSheet> createState() => _EquipmentWeightsSheetState();
}

class _EquipmentWeightsSheetState() extends State<EquipmentWeightsSheet> {
  static const _commonSteps = [
    WeightStep(5, WeightUnit.pounds),
    WeightStep(10, WeightUnit.pounds),
    WeightStep(2.5, WeightUnit.kilograms),
    WeightStep(5, WeightUnit.kilograms),
  ];
  static const _exampleCount = 6;

  late WeightUnit _shownIn = widget.exercise.weightUnit;
  late bool _isTypingStep = !_commonSteps.contains(widget.exercise.weightStep);
  late WeightUnit _typedStepUnit = widget.exercise.weightStep.unit;

  /// Null while the typed step is no usable number.
  late WeightStep? _step = widget.exercise.weightStep;
  late final _typedStep = TextEditingController(
    text: widget.exercise.weightStep.label.split(' ').first,
  );

  @override
  void dispose() {
    _typedStep.dispose();
    super.dispose();
  }

  void _chooseStep(WeightStep step) => setState(() {
    _isTypingStep = false;
    _step = step;
  });

  void _readTypedStep() => setState(() {
    _isTypingStep = true;
    _step = WeightStep.parse(
      '${_typedStep.text.trim()} ${_typedStepUnit.label}',
    );
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        ELayout.spaceLg,
        ELayout.spaceLg,
        ELayout.spaceLg,
        ELayout.spaceLg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.exercise.name, style: EText.sectionTitle),
          ELayout.vSpace.lg,
          Text('One step on this equipment', style: EText.caption),
          ELayout.vSpace.sm,
          _stepChoices(),
          if (_isTypingStep) ...[ELayout.vSpace.sm, _otherStep()],
          ELayout.vSpace.lg,
          Text('Show weights in', style: EText.caption),
          ELayout.vSpace.sm,
          _unitChoices(_shownIn, (unit) => setState(() => _shownIn = unit)),
          ELayout.vSpace.lg,
          Text(_examples, style: EText.caption.muted),
          ELayout.vSpace.md,
          FilledButton(
            onPressed: _step == null ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );

  Widget _stepChoices() => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceSm,
    children: [
      for (final step in _commonSteps)
        _choice(
          step.label,
          isChosen: !_isTypingStep && _step == step,
          onChosen: () => _chooseStep(step),
        ),
      _choice('Other', isChosen: _isTypingStep, onChosen: _readTypedStep),
    ],
  );

  Widget _otherStep() => Row(
    children: [
      SizedBox(
        width: 80,
        child: TextField(
          controller: _typedStep,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _readTypedStep(),
          decoration: const InputDecoration(isDense: true),
        ),
      ),
      ELayout.hSpace.md,
      _unitChoices(_typedStepUnit, (unit) {
        _typedStepUnit = unit;
        _readTypedStep();
      }),
    ],
  );

  Widget _unitChoices(WeightUnit chosen, ValueChanged<WeightUnit> onChosen) =>
      Wrap(
        spacing: ELayout.spaceSm,
        children: [
          for (final unit in WeightUnit.values)
            _choice(
              unit.label,
              isChosen: unit == chosen,
              onChosen: () => onChosen(unit),
            ),
        ],
      );

  Widget _choice(
    String label, {
    required bool isChosen,
    required VoidCallback onChosen,
  }) => ChoiceChip(
    label: Text(label),
    selected: isChosen,
    showCheckmark: false,
    onSelected: (_) => onChosen(),
  );

  String get _examples {
    final WeightStep? step = _step;
    if (step == null) return 'Type the step as a number, such as 2.5.';
    final List<Weight> weights = [step.above(const Weight.kilograms(0))];
    while (weights.length < _exampleCount) {
      weights.add(step.above(weights.last));
    }
    final String shown = weights
        .map((weight) => weight.inputValue(_shownIn))
        .join(', ');
    return 'Your choices: $shown ${_shownIn.label} and up';
  }

  void _save() =>
      Navigator.of(context)
          .pop(EquipmentWeights(step: _step, shownIn: _shownIn));
}

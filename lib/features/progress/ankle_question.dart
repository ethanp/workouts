import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';

class const AnkleQuestion(final ActiveDay day) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => EvidenceSection(
    title: 'How do your ankles feel today?',
    explanation: 'Yesterday · ${day.activity}',
    child: FreedomChoices(
      measure: FreedomMeasure.ankles,
      day: day.date.dayKey,
      phase: FreedomPhase.nextDay,
      selected: day.answer?.reading,
    ),
  );
}

class const FreedomChoices({
  required final FreedomMeasure measure,
  required final String day,
  required final FreedomPhase phase,
  required final String? selected,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<FreedomChoices> createState() => _FreedomChoicesState();
}

class _FreedomChoicesState() extends ConsumerState<FreedomChoices> {
  bool _saving = false;
  @override
  Widget build(BuildContext context) {
    final choices = switch (widget.phase) {
      FreedomPhase.visibility => [
        widget.selected == 'hidden' ? 'Restore' : 'Hide',
      ],
      FreedomPhase.nextDay => [...widget.measure.options, 'Skip'],
      _ => widget.measure.options,
    };
    if (widget.measure.distance && widget.phase != FreedomPhase.visibility) {
      return TextButton(
        onPressed: _saving ? null : _enterDistance,
        child: Text(
          widget.selected == null
              ? 'Enter inches'
              : '${widget.selected} in · Edit',
        ),
      );
    }
    return Wrap(
      spacing: ELayout.spaceSm,
      runSpacing: ELayout.spaceXs,
      children: [
        for (final choice in choices)
          ChoiceChip(
            checkmarkColor: EColors.accent,
            label: Text(choice),
            selected: choice == widget.selected,
            onSelected: _saving
                ? null
                : (_) => _save(switch (choice) {
                    'Hide' => 'hidden',
                    'Restore' => 'shown',
                    _ => choice,
                  }),
          ),
      ],
    );
  }

  Future<void> _enterDistance() async {
    final observationDay = widget.day;
    final inches = await showDialog<String>(
      context: context,
      builder: (_) => _KneeDistance(widget.selected),
    );
    if (!mounted || inches == null || widget.day != observationDay) return;
    await _save(inches);
  }

  Future<void> _save(String value) async {
    final repository = ref.read(freedomRepositoryProvider);
    setState(() => _saving = true);
    try {
      await repository.save(
        FreedomObservation(
          day: widget.day,
          measure: widget.measure,
          phase: widget.phase,
          reading: value,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save. Try again. $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class const _KneeDistance(final String? initial) extends StatefulWidget {
  @override
  State<_KneeDistance> createState() => _KneeDistanceState();
}

class _KneeDistanceState() extends State<_KneeDistance> {
  late double? _inches = double.tryParse(widget.initial ?? '');
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Knee to wall'),
    content: TextFormField(
      initialValue: widget.initial,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'Toe to wall, heel down (in)',
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (text) => setState(() => _inches = double.tryParse(text)),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _inches != null && _inches!.isFinite && _inches! >= 0
            ? () => Navigator.pop(context, _inches.toString())
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}

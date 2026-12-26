import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/features/progress/ankle_question.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/features/progress/mobility_check.dart';
import 'package:workouts/features/progress/mobility_check_drawing.dart';
import 'package:workouts/models/freedom_observation.dart';

class const MobilityChecks(final PhysicalFreedom freedom)
    extends StatefulWidget {
  @override
  State<MobilityChecks> createState() => _MobilityChecksState();
}

class _MobilityChecksState() extends State<MobilityChecks> {
  FreedomPhase _phase = FreedomPhase.before;
  bool _manage = false;

  /// Starts on the first check never answered, so a new check explains itself
  /// and a familiar one stays a single tap.
  late MobilityCheck? _openGuide = MobilityCheck.values.firstWhereOrNull(
    (check) => _shown(check).isNotEmpty && !_wasEverAnswered(check),
  );

  List<FreedomMeasure> _shown(MobilityCheck check) =>
      check.measures.whereL((measure) => !widget.freedom.hidden(measure));

  bool _wasEverAnswered(MobilityCheck check) => widget.freedom.observations.any(
    (observation) =>
        observation.phase != FreedomPhase.visibility &&
        check.measures.contains(observation.measure),
  );

  @override
  Widget build(BuildContext context) => EvidenceSection(
    title: 'Posture & mobility',
    trailing: TextButton(
      onPressed: () => setState(() => _manage = !_manage),
      child: Text(_manage ? 'Done' : 'Manage'),
    ),
    explanation: _manage
        ? 'Hiding a check keeps its history.'
        : 'Do any one, in any order. Move slowly. A stretch is fine; stop at '
              'sharp pain, pinching or tingling.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceSm,
      children: _manage
          ? FreedomMeasure.values.mapL(_visibilityRow)
          : [
              _phaseChoice(),
              for (final check in MobilityCheck.values)
                if (_shown(check).isNotEmpty) _check(check),
            ],
    ),
  );

  Widget _visibilityRow(FreedomMeasure measure) => Row(
    children: [
      Expanded(
        child: Text(
          measure == FreedomMeasure.ankles
              ? 'Next-day ankle question'
              : measure.label,
          style: EText.label.medium,
        ),
      ),
      _choices(measure, FreedomPhase.visibility, 'all'),
    ],
  );

  Widget _phaseChoice() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ELayout.spaceXs,
    children: [
      SegmentedButton<FreedomPhase>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: FreedomPhase.before,
            label: Text('Before stretching'),
          ),
          ButtonSegment(
            value: FreedomPhase.after,
            label: Text('After stretching'),
          ),
        ],
        selected: {_phase},
        onSelectionChanged: (selection) =>
            setState(() => _phase = selection.single),
      ),
      Text(
        _phase == FreedomPhase.before
            ? 'Cold: before any warm-up, stretching or workout today.'
            : 'Within a few minutes of finishing your stretches.',
        style: EText.caption,
      ),
    ],
  );

  Widget _check(MobilityCheck check) {
    final isOpen = _openGuide == check;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        InkWell(
          onTap: () => setState(() => _openGuide = isOpen ? null : check),
          child: Row(
            children: [
              Expanded(child: Text(check.label, style: EText.label.medium)),
              Text(
                isOpen ? 'Close' : 'How to',
                style: EText.caption.copyWith(color: EColors.accentGlow),
              ),
            ],
          ),
        ),
        if (isOpen) _MobilityCheckGuide(check),
        ELayout.vSpace.xs,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ELayout.spaceXs,
          children: _shown(check).mapL(_answer),
        ),
      ],
    );
  }

  Widget _answer(FreedomMeasure measure) {
    final choices = _choices(
      measure,
      _phase,
      widget.freedom.history.now.dayKey,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (measure.side case final side?)
          Row(
            children: [
              SizedBox(width: 44, child: Text(side, style: EText.caption)),
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: choices),
              ),
            ],
          )
        else
          choices,
        if (widget.freedom.trend(measure, _phase) case final trend?)
          Text(trend, style: EText.caption),
        if (_phase == FreedomPhase.before)
          if (widget.freedom.overnight(measure) case final retention?)
            Text(retention, style: EText.caption),
      ],
    );
  }

  Widget _choices(FreedomMeasure measure, FreedomPhase phase, String day) =>
      FreedomChoices(
        measure: measure,
        day: day,
        phase: phase,
        selected: widget.freedom.reading(measure, phase, day)?.reading,
      );
}

class const _MobilityCheckGuide(final MobilityCheck check)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: ELayout.spaceSm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceSm,
      children: [
        Row(
          spacing: ELayout.spaceMd,
          children: [
            MobilityCheckDrawing(check),
            Expanded(child: _step('Set up', check.setUp)),
          ],
        ),
        _step('Do', check.movement),
        _step('Look for', check.lookFor),
        _step('Should feel like', check.shouldFeel),
        _whichAnswer(),
      ],
    ),
  );

  Widget _step(String heading, String instruction) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(heading, style: EText.caption.copyWith(color: EColors.textMuted)),
      Text(instruction, style: EText.body.small),
    ],
  );

  Widget _whichAnswer() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'What to record',
        style: EText.caption.copyWith(color: EColors.textMuted),
      ),
      for (final answer in check.answers)
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: answer.answer, style: EText.label.medium),
              TextSpan(text: '  ${answer.meaning}'),
            ],
          ),
          style: EText.body.small,
        ),
    ],
  );
}

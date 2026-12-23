import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/movement_answer.dart';
import 'package:workouts/features/progress/answer_verdict_mark.dart';
import 'package:workouts/features/progress/evidence/evidence_screen.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/features/progress/movement_self_check_sheet.dart';
import 'package:workouts/models/movement_self_check.dart';

/// The latest self-check against the one before, and a way to do one now.
class const MovementEvidenceScreen() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return EvidenceScreen<MovementAnswer>(
      answerOf: (history) => history.movement,
      evidenceOf: (_, movement) => [
        if (movement.changes.isNotEmpty)
          _latestAgainstPrevious(movement)
        else if (movement.latest != null)
          _onlyCheck(movement.latest!),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () => MovementSelfCheckSheet.show(context),
            child: const Text('Do the movement check'),
          ),
        ),
      ],
    );
  }

  Widget _latestAgainstPrevious(MovementAnswer movement) {
    return EvidenceSection(
      title: 'Since the last check',
      explanation:
          '${movement.previous!.recordedAt.monthDayCaption} → '
          '${movement.latest!.recordedAt.monthDayCaption}',
      child: ELabelValueTable(
        rows: [
          for (final change in movement.changes)
            _row(
              change.label,
              '${change.previous} → ${change.latest}',
              AnswerVerdictMark(change.verdict),
            ),
        ],
      ),
    );
  }

  Widget _onlyCheck(MovementSelfCheck selfCheck) {
    return EvidenceSection(
      title: 'Your check',
      explanation: selfCheck.recordedAt.monthDayCaption,
      child: ELabelValueTable(
        rows: [
          _row('Left leg balance', '${selfCheck.leftLegBalanceSeconds} s'),
          _row('Right leg balance', '${selfCheck.rightLegBalanceSeconds} s'),
          _row('Deep squat', selfCheck.deepSquat.label),
          _row('Left shoulder rotation', selfCheck.leftShoulderRotation.label),
          _row(
            'Right shoulder rotation',
            selfCheck.rightShoulderRotation.label,
          ),
        ],
      ),
    );
  }

  Widget _row(String item, String values, [Widget? mark]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item,
                  style: EText.label.small.copyWith(color: EColors.textMuted),
                ),
                Text(values, style: EText.body.small),
              ],
            ),
          ),
          ?mark,
        ],
      ),
    );
  }
}

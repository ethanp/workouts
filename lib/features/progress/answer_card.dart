import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/features/progress/answer_trends.dart';
import 'package:workouts/features/progress/answer_verdict_mark.dart';
import 'package:workouts/features/progress/progress_panel.dart';

/// One answer on Progress; tapping it opens [evidence].
class const AnswerCard({
  required final ProgressAnswer answer,
  required final AnswerTrend? trend,
  required final Widget evidence,

  /// What to do about it, under the sentence.
  final String? nextStep,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ProgressPanel(
      onActivated: () =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => evidence)),
      // In a row of the grid, the cards' trends line up along the bottom.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titleAndVerdict(),
              ELayout.vSpace.xs,
              Text(answer.sentence, style: EText.body.small),
              if (nextStep != null)
                Text(
                  nextStep!,
                  style: EText.body.small.copyWith(fontWeight: FontWeight.w600),
                ),
            ],
          ),
          if (trend != null)
            Padding(
              padding: const EdgeInsets.only(top: ELayout.spaceSm),
              child: trend,
            ),
        ],
      ),
    );
  }

  Widget _titleAndVerdict() {
    return Row(
      children: [
        Expanded(child: Text(answer.title, style: EText.sectionTitle)),
        AnswerVerdictMark(answer.verdict),
        ELayout.hSpace.xs,
        const Icon(Icons.chevron_right, size: 18, color: EColors.textMuted),
      ],
    );
  }
}

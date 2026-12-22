import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/progress_answer.dart';

/// A verdict in words, with a shape of its own so it reads without color.
/// "Not enough yet" is quiet: it is not a warning.
class const AnswerVerdictMark(final AnswerVerdict verdict)
    extends StatelessWidget {
  IconData get _icon => switch (verdict) {
    AnswerVerdict.better => Icons.trending_up,
    AnswerVerdict.steady => Icons.trending_flat,
    AnswerVerdict.worse => Icons.trending_down,
    AnswerVerdict.notEnoughYet => Icons.more_horiz,
  };

  Color get _color => switch (verdict) {
    AnswerVerdict.better => EColors.success,
    AnswerVerdict.steady => EColors.textSecondary,
    AnswerVerdict.worse => EColors.warning,
    AnswerVerdict.notEnoughYet => EColors.textMuted,
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_icon, size: ELayout.typeSize(18), color: _color),
        ELayout.hSpace.xs,
        Text(
          verdict.label,
          style: EText.label.medium.copyWith(
            color: _color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

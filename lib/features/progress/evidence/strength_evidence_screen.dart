import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/strength_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/progress/answer_verdict_mark.dart';
import 'package:workouts/features/progress/evidence/best_set_chart.dart';
import 'package:workouts/features/progress/evidence/evidence_screen.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/features/progress/next_time_label.dart';

/// Set goals, then each lift and kettlebell move: its best set over time and
/// the last 4 weeks against the 4 before.
class const StrengthEvidenceScreen() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return EvidenceScreen<StrengthAnswer>(
      answerOf: (history) => history.strength,
      evidenceOf: (history, strength) => [
        if (strength.moves.isNotEmpty)
          Text(
            'Up or down is judged by weight and reps together, so more reps '
            'at a weight count too.',
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
        for (final goal in strength.goalProgress) _goal(goal),
        if (strength.moves.isEmpty)
          EvidenceSection(
            title: 'No weighted sets in the last 8 weeks',
            child: Text(
              'Log a lift or a kettlebell move with its weight and reps and '
              'it shows here.',
              style: EText.body.small,
            ),
          ),
        for (final move in strength.moves) _move(history, move),
      ],
    );
  }

  Widget _goal(StrengthGoalProgress goal) {
    final target =
        '${goal.targetWeight.spacedLabel(goal.unit)} x ${goal.targetReps}';
    return EvidenceSection(
      title: 'Goal: ${goal.goalTitle}',
      explanation: '${goal.moveName}, best in the last 8 weeks.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EProgressMeter(
            value: goal.share,
            leadingLabel: goal.reached
                ? 'Reached'
                : '${(goal.share * 100).floor()}% of the way',
            tone: goal.reached ? EStatusTone.success : EStatusTone.accent,
          ),
          ELayout.vSpace.xs,
          Text(
            '${goal.bestSet.label(goal.unit)} now, $target wanted',
            style: EText.caption,
          ),
        ],
      ),
    );
  }

  Widget _move(TrainingHistory history, StrengthMove move) {
    String best(StrengthPoint? point) =>
        point?.bestSet.label(move.unit) ?? 'none';
    return EvidenceSection(
      title: move.name,
      trailing: AnswerVerdictMark(move.verdict),
      explanation: 'Weight of each session\'s best set, ${move.unit.label}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BestSetChart(move: move, now: history.now),
          ELayout.vSpace.xs,
          Wrap(
            spacing: ELayout.spaceXl,
            children: [
              _bestSet(
                'Best, 4 weeks before',
                best(move.bestInFourWeeksBefore),
              ),
              _bestSet('Best, last 4 weeks', best(move.bestInLastFourWeeks)),
            ],
          ),
          _nextTime(history, move),
        ],
      ),
    );
  }

  Widget _nextTime(TrainingHistory history, StrengthMove move) => Consumer(
    builder: (context, ref, _) {
      final nextTime = move.nextTimeLabel(
        history,
        ref.watch(locationsProvider).value ?? [],
      );
      if (nextTime == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: ELayout.spaceXs),
        child: Text(
          nextTime,
          style: EText.body.small.copyWith(fontWeight: FontWeight.w600),
        ),
      );
    },
  );

  Widget _bestSet(String window, String set) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(window, style: EText.label.small.copyWith(color: EColors.textMuted)),
      Text(set, style: EText.label.large),
    ],
  );
}

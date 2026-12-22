import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/movement_self_check.dart';

/// One item of the self-check, latest against previous.
class const MovementChange({
  required final String label,
  required final String previous,
  required final String latest,

  /// Never [AnswerVerdict.notEnoughYet].
  required final AnswerVerdict verdict,
});

/// Did the latest self-check go better than the one before?
class const MovementAnswer({
  required super.verdict,
  required super.sentence,
  required final List<MovementChange> changes,
  final MovementSelfCheck? latest,
  final MovementSelfCheck? previous,
}) extends ProgressAnswer {
  /// Balance times wobble by this much from try to try.
  static const _smallestBalanceChangeSeconds = 3;

  factory fromHistory(TrainingHistory history) {
    final selfChecks = history.selfChecks;
    if (selfChecks.length < 2) {
      return MovementAnswer(
        verdict: AnswerVerdict.notEnoughYet,
        sentence: selfChecks.isEmpty
            ? 'Do the movement check to start tracking this.'
            : 'One more movement check will show a change.',
        changes: const [],
        latest: selfChecks.lastOrNull,
      );
    }
    final latest = selfChecks.last;
    final previous = selfChecks[selfChecks.length - 2];
    final changes = [
      _balanceChange(
        'Left leg balance',
        previous.leftLegBalanceSeconds,
        latest.leftLegBalanceSeconds,
      ),
      _balanceChange(
        'Right leg balance',
        previous.rightLegBalanceSeconds,
        latest.rightLegBalanceSeconds,
      ),
      _qualityChange('Deep squat', previous.deepSquat, latest.deepSquat),
      _qualityChange(
        'Left shoulder rotation',
        previous.leftShoulderRotation,
        latest.leftShoulderRotation,
      ),
      _qualityChange(
        'Right shoulder rotation',
        previous.rightShoulderRotation,
        latest.rightShoulderRotation,
      ),
    ];
    final improved = changes
        .where((change) => change.verdict == AnswerVerdict.better)
        .toList();
    final slipped = changes
        .where((change) => change.verdict == AnswerVerdict.worse)
        .toList();
    final verdict = improved.length > slipped.length
        ? AnswerVerdict.better
        : slipped.length > improved.length
        ? AnswerVerdict.worse
        : AnswerVerdict.steady;
    return MovementAnswer(
      verdict: verdict,
      sentence: switch (verdict) {
        AnswerVerdict.better =>
          '${_named(improved)} improved since last check.',
        AnswerVerdict.worse =>
          '${_named(slipped)} came in lower than last check.',
        _ =>
          improved.isEmpty
              ? 'Your movement check matches the last one.'
              : 'Some movements improved and some came in lower.',
      },
      changes: changes,
      latest: latest,
      previous: previous,
    );
  }

  @override
  String get title => 'Movement';

  static MovementChange _balanceChange(String label, int before, int after) {
    final smallest = math.max(_smallestBalanceChangeSeconds, before / 10);
    return MovementChange(
      label: label,
      previous: '$before s',
      latest: '$after s',
      verdict: (after - before).abs() < smallest
          ? AnswerVerdict.steady
          : after > before
          ? AnswerVerdict.better
          : AnswerVerdict.worse,
    );
  }

  static MovementChange _qualityChange(
    String label,
    MovementQuality before,
    MovementQuality after,
  ) => MovementChange(
    label: label,
    previous: before.label,
    latest: after.label,
    verdict: after == before
        ? AnswerVerdict.steady
        : after.index > before.index
        ? AnswerVerdict.better
        : AnswerVerdict.worse,
  );

  static String _named(List<MovementChange> changes) {
    if (changes.length == 1) return changes.single.label;
    final first = changes.first.label;
    if (changes.length == 2) {
      return '$first and ${changes.last.label.toLowerCase()}';
    }
    return '$first and ${changes.length - 1} others';
  }
}

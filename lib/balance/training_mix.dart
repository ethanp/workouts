import 'package:collection/collection.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_block.dart';

extension DueTrainingKind on TrainingKind {
  /// The one plain sentence about why this kind, without its full stop.
  String get dueSentence => switch (this) {
    TrainingKind.gymStrength => 'Your legs and arms are due some heavier work',
    TrainingKind.kettlebellFunctional =>
      'Your core and balance are due some kettlebell work',
    TrainingKind.heavyClub => 'Your shoulders are due some rotation',
    TrainingKind.pilatesBall => 'Your spine is due some core control',
    TrainingKind.chiGongMobility => 'Your posture is due some easy movement',
  };

  /// Settles kinds that are otherwise equally due, following the good week:
  /// the gym twice, then kettlebells and clubs at home, then the short ones
  /// that rotate and are never owed.
  int get _goodWeekRank => switch (this) {
    TrainingKind.gymStrength => 0,
    TrainingKind.kettlebellFunctional => 1,
    TrainingKind.heavyClub => 2,
    TrainingKind.chiGongMobility => 3,
    TrainingKind.pilatesBall => 4,
  };
}

class const KindAttention({
  required final TrainingKind kind,

  /// Null when this kind has never been logged.
  final DateTime? lastTrained,
  final int? daysSince,

  /// Sessions that included it in the last 8 weeks.
  required final int sessionsInLastEightWeeks,
});

/// When each kind of training was last done, most due first.
///
/// Only an exercise with a logged set counts, and one without a kind counts
/// toward nothing. A warm-up or cooldown does not count beside other work:
/// a minute of dead bugs before squats is not a Pilates session.
class const TrainingMix(final List<KindAttention> mostDueFirst) {
  factory fromHistory(TrainingHistory history) {
    final sessionDatesByKind = <TrainingKind, List<DateTime>>{};
    for (final session in history.sessions) {
      final kinds = _kindsTrainedIn(session);
      for (final kind in kinds) {
        sessionDatesByKind.putIfAbsent(kind, () => []).add(session.startedAt);
      }
    }

    final attention = [
      for (final kind in TrainingKind.values)
        KindAttention(
          kind: kind,
          lastTrained: sessionDatesByKind[kind]?.last,
          daysSince: switch (sessionDatesByKind[kind]?.last) {
            null => null,
            final lastTrained => history.daysAgo(lastTrained),
          },
          sessionsInLastEightWeeks:
              sessionDatesByKind[kind]
                  ?.where(
                    (date) =>
                        history.isInLastFourWeeks(date) ||
                        history.isInFourWeeksBefore(date),
                  )
                  .length ??
              0,
        ),
    ];
    // Never trained is the most due, then longest ago, then least often.
    attention.sort((first, second) {
      final byAge = (second.daysSince ?? 1 << 30).compareTo(
        first.daysSince ?? 1 << 30,
      );
      if (byAge != 0) return byAge;
      final byFrequency = first.sessionsInLastEightWeeks.compareTo(
        second.sessionsInLastEightWeeks,
      );
      if (byFrequency != 0) return byFrequency;
      return first.kind._goodWeekRank.compareTo(second.kind._goodWeekRank);
    });
    return TrainingMix(attention);
  }

  static Set<TrainingKind> _kindsTrainedIn(Session session) {
    final loggedBlocks = session.blocks.where((block) => block.logs.isNotEmpty);
    final mainBlocks = loggedBlocks.where(
      (block) =>
          block.type != WorkoutBlockType.warmup &&
          block.type != WorkoutBlockType.cooldown,
    );
    return {
      for (final block in mainBlocks.isEmpty ? loggedBlocks : mainBlocks)
        for (final exercise in block.exercises)
          if (block.logs.any((log) => log.exerciseId == exercise.id))
            ?exercise.trainingKind,
    };
  }

  KindAttention of(TrainingKind kind) =>
      mostDueFirst.firstWhere((attention) => attention.kind == kind);

  /// The most due kind that can be done: [canBeDone] is where the caller
  /// applies the location, its equipment, the time and a sore ankle. Null when
  /// it rules out every kind.
  TrainingKind? mostDue({bool Function(TrainingKind kind)? canBeDone}) =>
      mostDueFirst
          .map((attention) => attention.kind)
          .firstWhereOrNull((kind) => canBeDone?.call(kind) ?? true);
}

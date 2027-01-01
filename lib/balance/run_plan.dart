import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/models/hr_zone_time.dart';

/// A walk, then rounds of jogging and walking, then an easy walk.
class const WalkJog({
  required final int rounds,
  required final int jogSeconds,
  required final int walkSeconds,
}) {
  static const openingWalkSeconds = 5 * 60;
  static const closingWalkSeconds = 5 * 60;

  /// Easiest first. Each step adds at most 2.5 minutes of jogging to the one
  /// before, because ankles and Achilles tendons adapt slower than fitness.
  static const steps = [
    WalkJog(rounds: 6, jogSeconds: 60, walkSeconds: 120),
    WalkJog(rounds: 8, jogSeconds: 60, walkSeconds: 120),
    WalkJog(rounds: 7, jogSeconds: 90, walkSeconds: 90),
    WalkJog(rounds: 8, jogSeconds: 90, walkSeconds: 90),
    WalkJog(rounds: 7, jogSeconds: 120, walkSeconds: 60),
    WalkJog(rounds: 8, jogSeconds: 120, walkSeconds: 60),
    WalkJog(rounds: 6, jogSeconds: 180, walkSeconds: 60),
    WalkJog(rounds: 5, jogSeconds: 240, walkSeconds: 60),
    WalkJog(rounds: 4, jogSeconds: 330, walkSeconds: 60),
    WalkJog(rounds: 3, jogSeconds: 480, walkSeconds: 60),
    WalkJog(rounds: 2, jogSeconds: 780, walkSeconds: 60),
    WalkJog(rounds: 1, jogSeconds: 1680, walkSeconds: 0),
  ];

  int get totalJogSeconds => rounds * jogSeconds;

  int get totalSeconds =>
      openingWalkSeconds +
      rounds * (jogSeconds + walkSeconds) +
      closingWalkSeconds;

  /// A run this long did every jog, even if the last walks were left out.
  int get secondsToEndOfLastJog =>
      totalSeconds - closingWalkSeconds - walkSeconds;

  /// "6 × 1 min jog, 2 min walk".
  String get label => rounds == 1
      ? '${_minutes(jogSeconds)} jog'
      : '$rounds × ${_minutes(jogSeconds)} jog, ${_minutes(walkSeconds)} walk';

  static String _minutes(int seconds) =>
      '${(seconds / 60).toString().replaceFirst('.0', '')} min';

  static final paceCue =
      'Slow enough to talk in full sentences, about '
      '${HrZone.zone2.upperBpm} bpm or less.';
  static const stepsCue = 'Short, quick and quiet, landing under your hips.';
  static const groundCue =
      'Flat and even. Hills and soft sand ask more of the Achilles.';
  static const stopCue =
      'Walk home if pain is sharp, makes you limp, or keeps building in an '
      'ankle or Achilles.';
}

/// What to do about running today. The coach judges it; [RunPlan.byFixedRules]
/// answers when the coach does not, and says how far along the walk-jogs the
/// recorded runs have got.
sealed class const RunPlan({required final String reason}) {
  /// The first walk-jog again after this long without a run.
  static const _daysOffToStartAgain = 28;

  /// One step easier after this long without a run.
  static const _daysOffToEaseBack = 14;

  static const _gentler = 'Walk or use the elliptical if that is comfortable.';

  /// From recorded runs, next-day ankle answers, the latest check-in and any
  /// current leg or foot symptom in the Health log.
  factory byFixedRules(TrainingHistory history, SymptomLog symptomLog) {
    final runDays = _RunDay.allIn(history);
    final ranToday = runDays.lastOrNull?.daysAgo == 0;
    if (ranToday) return const RunAnotherDay.afterTodaysRun();
    if (symptomLog.currentLegOrFootSymptom(history) case final symptom?) {
      return RunAnotherDay(
        reason:
            'Your Health log has ${symptom.name.toLowerCase()} from the last '
            '3 days. $_gentler',
      );
    }
    if (_reasonNotToRunToday(history, runDays) case final reason?) {
      return RunAnotherDay(reason: reason);
    }
    return _walkJogAfter(runDays);
  }

  static bool hasRunToday(TrainingHistory history) =>
      _RunDay.allIn(history).lastOrNull?.daysAgo == 0;

  /// The walk-jog the recorded runs and ankle answers have earned, whether or
  /// not today is a day to run it. The coach may pick no harder one.
  static WalkJogToday earnedWalkJog(TrainingHistory history) =>
      _walkJogAfter(_RunDay.allIn(history));

  static WalkJogToday _walkJogAfter(List<_RunDay> runDays) {
    if (runDays.isEmpty) {
      return WalkJogToday(
        walkJog: WalkJog.steps.first,
        reason: 'A first run, so the jogs are short.',
      );
    }
    var next = const _NextStep(0, '');
    for (final (index, runDay) in runDays.indexed) {
      final afterRun = _afterRun(runDay, next.step);
      final daysOff =
          runDay.daysAgo -
          (index + 1 < runDays.length ? runDays[index + 1].daysAgo : 0);
      next = switch (daysOff) {
        >= _daysOffToStartAgain => _NextStep(
          0,
          '${daysOff ~/ 7} weeks since your last run, so it starts gently '
          'again.',
        ),
        >= _daysOffToEaseBack => _NextStep(
          _oneDown(afterRun.step),
          '$daysOff days since your last run, so it eases back in.',
        ),
        _ => afterRun,
      };
    }
    return WalkJogToday(walkJog: WalkJog.steps[next.step], reason: next.reason);
  }

  static _NextStep _afterRun(_RunDay runDay, int step) {
    switch (runDay.response) {
      case AnkleResponse.sore || AnkleResponse.changed:
        return _NextStep(
          _oneDown(step),
          'Your last run left your ankles sore, so this one is gentle.',
        );
      case AnkleResponse.aware:
        return _NextStep(
          step,
          'You were aware of your ankles after the last run, so it repeats.',
        );
      case null:
        return _NextStep(
          step,
          'There is no ankle answer for the day after your last run, so it '
          'repeats.',
        );
      case AnkleResponse.unnoticed:
        if (runDay.longestSeconds < WalkJog.steps[step].secondsToEndOfLastJog) {
          return _NextStep(
            step,
            'Your ankles went unnoticed after a shorter run, so it stays '
            'here.',
          );
        }
        if (step == WalkJog.steps.length - 1) {
          return _NextStep(
            step,
            'Your ankles went unnoticed. Stay here and enjoy it.',
          );
        }
        return _NextStep(
          step + 1,
          'Your ankles went unnoticed after the last run, so it adds a little.',
        );
    }
  }

  static int _oneDown(int step) => step == 0 ? 0 : step - 1;

  static String? _reasonNotToRunToday(
    TrainingHistory history,
    List<_RunDay> runDays,
  ) {
    final lastRun = runDays.lastOrNull;
    if (history.soreAnkles.firstOrNull case final ankle?) {
      return 'Your latest check-in has ${ankle.label.toLowerCase()} pain. '
          '$_gentler';
    }
    if (history.freedom.yesterday?.response?.asksForRest ?? false) {
      return 'Your ankles are not happy today. $_gentler';
    }
    if (lastRun?.daysAgo == 1) {
      return 'You ran yesterday, and your ankles get a day between runs.';
    }
    if (lastRun?.daysAgo == 2 && (lastRun!.response?.asksForRest ?? false)) {
      return 'Your last run left your ankles sore, so they get two full days. '
          '$_gentler';
    }
    return null;
  }

  /// One line for the workout coach.
  String get coachNote;
}

class const WalkJogToday({
  required final WalkJog walkJog,
  required super.reason,
}) extends RunPlan {
  @override
  String get coachNote =>
      'Suggested for today: ${walkJog.label}, '
      '${walkJog.totalSeconds ~/ 60} min in all. $reason';
}

class const RunAnotherDay({required super.reason, final bool ranToday = false})
    extends RunPlan {
  const new afterTodaysRun()
    : this(
        ranToday: true,
        reason: 'Tomorrow’s ankle answer decides the next one.',
      );

  String get title => ranToday ? 'Run done for today' : 'No run today';

  @override
  String get coachNote => '$title. $reason';
}

/// An index into [WalkJog.steps] and why it is that one.
class const _NextStep(final int step, final String reason);

class const _RunDay({
  required final int daysAgo,
  required final int longestSeconds,
  required final AnkleResponse? response,
}) {
  /// Oldest first. Leaves out days whose runs were stopped after a moment, for
  /// which the ankle question is not asked either.
  static List<_RunDay> allIn(TrainingHistory history) {
    final runsByDay = groupBy(
      history.cardioWorkouts.where(
        (workout) => Outing.of(workout) == Outing.run,
      ),
      (workout) => workout.startedAt.toLocal().dayKey,
    );
    return [
      for (final MapEntry(key: day, value: runs) in runsByDay.entries)
        if (runs.map((run) => run.durationSeconds).max case final longest
            when longest >= PhysicalFreedom.shortestAskedSeconds)
          _RunDay(
            daysAgo: history.daysAgo(runs.first.startedAt),
            longestSeconds: longest,
            response: history.freedom
                .reading(FreedomMeasure.ankles, FreedomPhase.nextDay, day)
                ?.ankleResponse,
          ),
    ];
  }
}

import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/distance_bucket.dart';
import 'package:workouts/models/freedom_observation.dart';

enum Outing({required final String label}) {
  run(label: 'Running'),
  walk(label: 'Walking'),
  mixed(label: 'Running and walking');

  static Outing? of(CardioWorkout workout) => switch (workout.activityType) {
    CardioType.outdoorRun || CardioType.indoorRun => run,
    CardioType.outdoorWalk || CardioType.indoorWalk => walk,
    _ => null,
  };
}

class const ActiveDay({
  required final List<CardioWorkout> workouts,
  required final FreedomObservation? answer,
}) {
  DateTime get date => workouts.first.startedAt.toLocal();
  int get seconds => workouts.map((workout) => workout.durationSeconds).sum;
  Outing get kind => workouts.map(Outing.of).toSet().length > 1
      ? Outing.mixed
      : Outing.of(workouts.first)!;
  AnkleResponse? get response => AnkleResponse.values.firstWhereOrNull(
    (response) => response.label == answer?.reading,
  );
  String get activity {
    final time = seconds >= 3600
        ? Duration(seconds: seconds).formattedHm
        : '${seconds ~/ 60} min';
    return '${kind.label} · $time';
  }
}

class const OutingHistory(final Outing kind, final List<ActiveDay> days) {
  Iterable<CardioWorkout> get workouts => days
      .expand((day) => day.workouts)
      .where((workout) => Outing.of(workout) == kind);

  CardioWorkout? longest(
    Iterable<ActiveDay> period, {
    bool unnoticed = false,
  }) => maxBy(
    period
        .where(
          (day) =>
              !unnoticed ||
              day.kind == kind && day.response == AnkleResponse.unnoticed,
        )
        .expand((day) => day.workouts)
        .where(
          (workout) =>
              Outing.of(workout) == kind && workout.displayDistanceMeters > 0,
        ),
    (workout) => workout.displayDistanceMeters,
  );

  String describe(CardioWorkout workout) => [
    workout.startedAt.toLocal().monthDayCaption,
    if (workout.displayDistanceMeters > 0) ...[
      workout.displayDistanceMeters.milesCaption,
      workout.displayDistanceMeters.milePaceCaption(workout.duration),
    ] else
      workout.duration.formattedMinutesSeconds,
    if (workout.averageHeartRateBpm case final bpm? when bpm > 0)
      '${bpm.round()} bpm',
  ].join(' · ');
}

class PhysicalFreedom(
  final TrainingHistory history,
  final List<FreedomObservation> observations,
) {
  late final _readings = {
    for (final observation in observations) observation.id: observation,
  };
  late final days = _activeDays();
  late final runs = OutingHistory(Outing.run, days);
  late final walks = OutingHistory(Outing.walk, days);

  List<ActiveDay> _activeDays() {
    final byDay = groupBy(
      history.cardioWorkouts.where(
        (workout) =>
            workout.activityType.isRunOrWalk &&
            workout.durationSeconds > 0 &&
            history.daysAgo(workout.startedAt) < 56,
      ),
      (workout) => workout.startedAt.toLocal().dayKey,
    );
    return [
      for (final entry in byDay.entries)
        ActiveDay(
          workouts: entry.value,
          answer: reading(
            FreedomMeasure.ankles,
            FreedomPhase.nextDay,
            entry.key,
          ),
        ),
    ];
  }

  FreedomObservation? reading(
    FreedomMeasure measure,
    FreedomPhase phase,
    String day,
  ) => _readings[FreedomObservation.key(measure, phase, day)];

  bool hidden(FreedomMeasure measure) =>
      reading(measure, FreedomPhase.visibility, 'all')?.reading == 'hidden';
  ActiveDay? get yesterday =>
      days.lastWhereOrNull((day) => history.daysAgo(day.date) == 1);

  /// A recording stopped after a moment is not worth a question.
  static const shortestAskedSeconds = 5 * 60;
  bool get ask =>
      yesterday != null &&
      yesterday!.seconds >= shortestAskedSeconds &&
      yesterday!.answer == null &&
      !hidden(FreedomMeasure.ankles);

  /// Comfort is separate evidence. A missing complaint cannot establish that
  /// the person did not notice their ankles.
  String? get nextDayComfort {
    final trainingDays = {
      for (final day in days) history.daysAgo(day.date),
      for (final session in history.pastSessions)
        if (session.blocks.any((block) => block.logs.isNotEmpty))
          history.daysAgo(session.startedAt),
    };
    final followUps = <int, bool>{};
    for (final check in history.checkIns) {
      final age = history.daysAgo(check.recordedAt);
      if (age >= 55 || !trainingDays.contains(age + 1)) continue;
      followUps[age] = check.isAllGood;
    }
    if (followUps.isEmpty) return null;
    return 'After a walk, run or logged session, ${followUps.values.where((clear) => clear).length} of ${followUps.length} days had All good as the latest check-in.';
  }

  String get summary {
    if (days.isEmpty) {
      if (nextDayComfort case final count?) return count;
      return 'Track how freely you move before and after stretching.';
    }
    final answered = days.where((day) => day.response != null);
    if (answered.isNotEmpty) {
      final quiet = answered
          .where((day) => day.response == AnkleResponse.unnoticed)
          .length;
      return 'Ankles went unnoticed on $quiet of ${answered.length} next-day check-ins over 8 weeks.';
    }
    final counts = [
      if (runs.workouts.isNotEmpty)
        '${runs.workouts.length} ${runs.workouts.length == 1 ? 'run' : 'runs'}',
      if (walks.workouts.isNotEmpty)
        '${walks.workouts.length} ${walks.workouts.length == 1 ? 'walk' : 'walks'}',
    ];
    return '${counts.join(' · ')} in 8 weeks. See distance, effort and recovery.';
  }

  List<FreedomObservation> series(FreedomMeasure measure, FreedomPhase phase) =>
      observations
          .where(
            (observation) =>
                observation.measure == measure &&
                observation.phase == phase &&
                history.daysAgo(observation.date) >= 0 &&
                history.daysAgo(observation.date) < 56,
          )
          .sortedBy((observation) => observation.day);

  String? trend(FreedomMeasure measure, FreedomPhase phase) {
    final values = series(measure, phase);
    if (values.isEmpty) return null;
    String period(List<FreedomObservation> checks) {
      if (measure.distance) {
        final mean = checks.map((check) => double.parse(check.reading)).average;
        return 'average ${mean.toStringAsFixed(2)} in (n=${checks.length})';
      }
      final easy = measure.options.last;
      return '${checks.where((check) => check.reading == easy).length}/${checks.length} ${easy.toLowerCase()}';
    }

    final earlier = values
        .where((value) => history.isInFourWeeksBefore(value.date))
        .toList();
    final recent = values
        .where((value) => history.isInLastFourWeeks(value.date))
        .toList();
    if (earlier.isEmpty) return '${period(recent)} in the last 4 weeks';
    if (recent.isEmpty) return '${period(earlier)} in the 4 weeks before';
    return '4 weeks before ${period(earlier)} → last 4 weeks ${period(recent)}';
  }

  /// Paired days only. An after-stretch reading cannot stand in for a
  /// baseline when checking whether the change lasted overnight.
  String? overnight(FreedomMeasure measure) {
    if (measure.distance) return null;
    final free = measure.options.last;
    final nextBaselines = <FreedomObservation>[];
    for (final after in series(measure, FreedomPhase.after)) {
      if (after.reading != free || history.daysAgo(after.date) == 0) continue;
      final next = reading(
        measure,
        FreedomPhase.before,
        after.date.shiftedByDays(1).dayKey,
      );
      if (next != null) nextBaselines.add(next);
    }
    if (nextBaselines.isEmpty) return null;
    final retained = nextBaselines
        .where((check) => check.reading == free)
        .length;
    return 'Still ${free.toLowerCase()} next day · $retained of ${nextBaselines.length} paired checks';
  }

  List<String> get coachNotes => [
    if (yesterday case final day?
        when day.response != null && !hidden(FreedomMeasure.ankles))
      'Yesterday: ${day.activity}. Ankles today: ${day.response!.label}.',
    for (final measure in FreedomMeasure.values)
      if (!hidden(measure))
        if (reading(measure, FreedomPhase.before, history.now.dayKey)
            case final check?)
          'Before stretching today: ${measure.label} ${check.display}.',
  ];
}

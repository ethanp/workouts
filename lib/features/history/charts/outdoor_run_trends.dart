import 'package:ethan_utils/ethan_utils.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/cardio_best_effort.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/distance_bucket.dart';
import 'package:workouts/widgets/metric_trend.dart';

extension DistanceBucketColor on DistanceBucket {
  Color get color => switch (this) {
    DistanceBucket.fourHundredMeters => const Color(0xFFFF9F0A),
    DistanceBucket.halfMile => const Color(0xFFFF6482),
    DistanceBucket.oneMile => EColors.accent,
    DistanceBucket.fiveK => const Color(0xFF30D158),
    DistanceBucket.fiveMiles => const Color(0xFF64D2FF),
  };
}

class const OutdoorRunTrends() {
  List<MetricTrend> build({
    required List<CardioWorkout> workouts,
    required List<CardioBestEffort> bestEfforts,
  }) {
    final chronologicalWorkouts = _outdoorRunsInStartOrder(workouts);
    return [
      ..._bestEffortPaces(bestEfforts),
      _runDistances(chronologicalWorkouts),
      _runningEase(chronologicalWorkouts),
      _averageHeartRates(chronologicalWorkouts),
      _maxHeartRates(chronologicalWorkouts),
      _calories(chronologicalWorkouts),
      _durations(chronologicalWorkouts),
    ];
  }

  List<CardioWorkout> _outdoorRunsInStartOrder(List<CardioWorkout> workouts) {
    return workouts
        .whereL(
          (workout) =>
              workout.activityType == CardioType.outdoorRun &&
              workout.durationSeconds > 0,
        )
        .sortedOn((workout) => workout.startedAt);
  }

  List<MetricTrend> _bestEffortPaces(List<CardioBestEffort> bestEfforts) {
    final byBucket = <DistanceBucket, List<CardioBestEffort>>{};
    for (final effort in bestEfforts) {
      if (effort.activityType != null &&
          effort.activityType != CardioType.outdoorRun) {
        continue;
      }
      (byBucket[effort.bucket] ??= []).add(effort);
    }

    return [
      for (final bucket in DistanceBucket.values)
        if (byBucket[bucket] != null && byBucket[bucket]!.length >= 2)
          MetricTrend(
            label: bucket.label,
            color: bucket.color,
            lowerIsBetter: true,
            points: byBucket[bucket]!
                .where((bestEffort) => bestEffort.workoutStartedAt != null)
                .map(
                  (bestEffort) => TrendPoint(
                    date: bestEffort.workoutStartedAt!,
                    value: bestEffort.paceSecondsPerUnit(metersPerMile),
                  ),
                )
                .toList(),
            formatValue: (paceValue) => paceValue.paceCaption,
          ),
    ];
  }

  MetricTrend _runDistances(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Distance',
      color: const Color(0xFF30D158),
      points: workouts
          .map(
            (workout) => TrendPoint(
              date: workout.startedAt,
              value: workout.distanceMeters.asMiles,
            ),
          )
          .toList(),
      formatValue: (distanceValue) => '${distanceValue.toStringAsFixed(1)}mi',
    );
  }

  /// Distance covered per heartbeat: higher is easier. Runs without heart rate
  /// have none.
  MetricTrend _runningEase(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Running ease',
      color: const Color(0xFFBF5AF2),
      points: workouts
          .where((workout) => workout.metersPerHeartbeat != null)
          .map(
            (workout) => TrendPoint(
              date: workout.startedAt,
              value: workout.metersPerHeartbeat!,
            ),
          )
          .toList(),
      formatValue: (metersPerHeartbeat) =>
          '${metersPerHeartbeat.toStringAsFixed(2)} m/beat',
    );
  }

  MetricTrend _averageHeartRates(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Avg HR',
      color: const Color(0xFFFF453A),
      points: workouts
          .where((workout) => workout.averageHeartRateBpm != null)
          .map(
            (workout) => TrendPoint(
              date: workout.startedAt,
              value: workout.averageHeartRateBpm!,
            ),
          )
          .toList(),
      formatValue: (heartRateValue) => '${heartRateValue.round()} bpm',
    );
  }

  MetricTrend _maxHeartRates(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Max HR',
      color: const Color(0xFFFF6961),
      points: workouts
          .where((workout) => workout.maxHeartRateBpm != null)
          .map(
            (workout) => TrendPoint(
              date: workout.startedAt,
              value: workout.maxHeartRateBpm!,
            ),
          )
          .toList(),
      formatValue: (heartRateValue) => '${heartRateValue.round()} bpm',
    );
  }

  MetricTrend _calories(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Calories',
      color: const Color(0xFFFFD60A),
      points: workouts
          .where((workout) => workout.energyKcal != null)
          .map(
            (workout) =>
                TrendPoint(date: workout.startedAt, value: workout.energyKcal!),
          )
          .toList(),
      formatValue: (caloriesValue) => '${caloriesValue.round()} kcal',
    );
  }

  MetricTrend _durations(List<CardioWorkout> workouts) {
    return MetricTrend(
      label: 'Duration',
      color: const Color(0xFF64D2FF),
      points: workouts
          .map(
            (workout) => TrendPoint(
              date: workout.startedAt,
              value: workout.durationSeconds.toDouble(),
            ),
          )
          .toList(),
      formatValue: (durationValue) =>
          Duration(seconds: durationValue.round()).formattedHm,
    );
  }
}

import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/cardio_quantity_sample.dart';
import 'package:workouts/models/cardio_route_point.dart';

/// GPS / HR / distance for one cardio session when the detail screen opens.
/// GPS points are stored per workout in Postgres and are not part of the
/// PowerSync bucket.
class const CardioWorkoutSeries({
  required final List<CardioRoutePoint> routePoints,
  required final List<CardioHeartRateSample> heartRateSamples,
  required final List<CardioQuantitySample> distanceSamples,
  final List<CardioQuantitySample> stepSamples = const [],
  final List<CardioQuantitySample> activeEnergySamples = const [],
  final List<CardioQuantitySample> basalEnergySamples = const [],
}) {
  static const empty = CardioWorkoutSeries(
    routePoints: [],
    heartRateSamples: [],
    distanceSamples: [],
  );

  /// Only what was recorded before [end].
  CardioWorkoutSeries until(DateTime end) {
    List<CardioQuantitySample> startedBefore(
      List<CardioQuantitySample> samples,
    ) => [
      for (final sample in samples)
        if (sample.startedAt.isBefore(end)) sample,
    ];
    return CardioWorkoutSeries(
      routePoints: [
        for (final point in routePoints)
          if (point.recordedAt?.isAfter(end) != true) point,
      ],
      heartRateSamples: heartRateSamples.until(end),
      distanceSamples: startedBefore(distanceSamples),
      stepSamples: startedBefore(stepSamples),
      activeEnergySamples: startedBefore(activeEnergySamples),
      basalEnergySamples: startedBefore(basalEnergySamples),
    );
  }
}

extension HeartRateSamplesUntil on List<CardioHeartRateSample> {
  List<CardioHeartRateSample> until(DateTime end) => [
    for (final sample in this)
      if (!sample.timestamp.isAfter(end)) sample,
  ];
}

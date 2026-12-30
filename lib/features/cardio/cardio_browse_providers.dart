import 'dart:async';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/cardio_best_effort.dart';
import 'package:workouts/models/cardio_calendar_day.dart';
import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/cardio_quantity_sample.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/cardio_workout_event.dart';
import 'package:workouts/models/cardio_workout_series.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/services/repositories/cardio_metrics_store.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
import 'package:workouts/services/repositories/stored_workout_route.dart';

part 'cardio_browse_providers.g.dart';

Stream<T> _watchRepo<T>(
  Ref ref,
  Stream<T> Function(CardioRepositoryPowerSync) watchFn,
) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) {
    final streamController = StreamController<T>();
    ref.onDispose(streamController.close);
    return streamController.stream;
  }
  return watchFn(CardioRepositoryPowerSync(powerSyncDatabase));
}

Duration? _neverRetry(int retryCount, Object error) => null;

@riverpod
Stream<List<CardioWorkout>> cardioWorkouts(Ref ref) => _watchRepo(
  ref,
  (cardioRepository) => cardioRepository.watchCardioWorkouts(),
);

@riverpod
Stream<List<CardioCalendarDay>> cardioCalendarDays(Ref ref) =>
    _watchRepo(ref, (cardioRepository) => cardioRepository.watchCalendarDays());

@riverpod
Future<CardioWorkoutSeries> cardioWorkoutSeries(
  Ref ref,
  String workoutId,
) async {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) return CardioWorkoutSeries.empty;
  final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
  final workout = await cardioRepository.getWorkout(workoutId);
  if (workout == null || workout.externalWorkoutId.isEmpty) {
    return CardioWorkoutSeries.empty;
  }
  await ref.watch(healthKitPermissionProvider.future);
  final healthKitSeries = await ref
      .read(healthKitBridgeProvider)
      .fetchCardioWorkoutSeries(
        workoutId: workout.id,
        externalWorkoutId: workout.externalWorkoutId,
        endedAt: workout.endedAt,
      );
  final storedRoute = StoredWorkoutRoute(ref.read(postgrestUrlProvider));
  final CardioWorkoutSeries series;
  if (healthKitSeries.routePoints.length >= 2) {
    await storedRoute.replace(workout.id, healthKitSeries.routePoints);
    series = healthKitSeries;
  } else {
    final storedPoints = await storedRoute.pointsFor(workout.id);
    series = storedPoints.length >= 2
        ? CardioWorkoutSeries(
            routePoints: storedPoints,
            heartRateSamples: healthKitSeries.heartRateSamples,
            distanceSamples: healthKitSeries.distanceSamples,
          ).until(workout.endedAt)
        : healthKitSeries;
  }
  try {
    await cardioRepository.persistDerivedFromHealthKitSeries(
      workout: workout,
      series: series,
    );
  } on StateError {
    return series;
  }
  return series;
}

@riverpod
Future<List<CardioRoutePoint>> cardioRoutePoints(
  Ref ref,
  String workoutId,
) async =>
    (await ref.watch(cardioWorkoutSeriesProvider(workoutId).future))
        .routePoints;

/// Read from Apple Health on this device each time; only the zone minutes are
/// stored and synced. Reads again whenever Health access has been asked for.
///
/// Throws [AppleHealthUnreadable] when Apple Health cannot be asked. Never
/// retried by itself: Riverpod's default would show a spinner for the 38
/// seconds of its ten retries before the reason.
@Riverpod(retry: _neverRetry)
Future<List<CardioHeartRateSample>> cardioHeartRateSamples(
  Ref ref,
  String workoutId,
) async {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) return const [];
  final workout = await CardioRepositoryPowerSync(powerSyncDatabase)
      .getWorkout(workoutId);
  if (workout == null || workout.externalWorkoutId.isEmpty) return const [];
  await ref.watch(healthKitPermissionProvider.future);
  final expandedHeartRate = await ref
      .read(healthKitBridgeProvider)
      .fetchCardioHeartRateForZones(
        workoutId: workout.id,
        externalWorkoutId: workout.externalWorkoutId,
        endedAt: workout.endedAt,
      );
  final seriesHeartRate = expandedHeartRate.length >= 2
      ? const <CardioHeartRateSample>[]
      : (await ref.watch(cardioWorkoutSeriesProvider(workoutId).future))
            .heartRateSamples;
  final heartRateSamples = seriesHeartRate.length > expandedHeartRate.length
      ? seriesHeartRate
      : expandedHeartRate;
  await CardioMetricsStore(powerSyncDatabase).correctZoneTimeFromHeartRate(
    workoutId: workout.id,
    heartRateSamples: heartRateSamples,
  );
  return heartRateSamples;
}

@riverpod
Future<List<CardioQuantitySample>> cardioDistanceSamples(
  Ref ref,
  String workoutId,
) async =>
    (await ref.watch(cardioWorkoutSeriesProvider(workoutId).future))
        .distanceSamples;

@riverpod
Stream<List<CardioWorkoutEvent>> cardioWorkoutEvents(
  Ref ref,
  String workoutId,
) => _watchRepo(
  ref,
  (cardioRepository) => cardioRepository.watchWorkoutEvents(workoutId),
);

@riverpod
Stream<List<CardioBestEffort>> cardioBestEfforts(Ref ref) =>
    _watchRepo(ref, (cardioRepository) => cardioRepository.watchBestEfforts());

@riverpod
Stream<int> workoutsMissingMetricsCount(Ref ref) => _watchRepo(
  ref,
  (cardioRepository) => cardioRepository.watchWorkoutsMissingMetricsCount(),
);

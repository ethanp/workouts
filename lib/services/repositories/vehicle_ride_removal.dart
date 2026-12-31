import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/models/cardio_quantity_sample.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/cardio_workout_event.dart';
import 'package:workouts/models/cardio_workout_series.dart';
import 'package:workouts/services/health_kit_bridge.dart';

import 'cardio_metrics_store.dart';
import 'stored_workout_route.dart';

const _log = ELogger('VehicleRideRemoval');

/// Ends an outing where a car ride begins, for a workout left recording on the
/// way home. Apple Health keeps the whole recording: only the app that saved a
/// workout may change it.
///
/// Each outdoor workout is looked at once, while `recorded_ended_at` is null.
/// One whose route, or whose distance before a ride, Apple Health does not
/// return is left for later.
class VehicleRideRemoval({
  required final SqliteConnection powerSync,
  required final HealthKitBridge healthKit,
  required final StoredWorkoutRoute storedRoute,
}) {
  Future<void> removeFromUncheckedWorkouts() async {
    final workoutRows = await powerSync.getAll('''
      SELECT w.* FROM cardio_workouts w
      WHERE ${CardioMetricsStore.workoutsSinceFirstDayWhere}
        AND w.recorded_ended_at IS NULL
      ORDER BY w.started_at DESC
    ''');
    for (final workoutRow in workoutRows) {
      final workout = CardioWorkout.fromRow(workoutRow);
      final vehicleSpeed = workout.activityType.vehicleSpeedMetersPerSecond;
      if (vehicleSpeed == null) continue;
      final CardioWorkoutSeries series;
      try {
        series = await healthKit.fetchCardioWorkoutSeries(
          workoutId: workout.id,
          externalWorkoutId: workout.externalWorkoutId,
          endedAt: workout.endedAt,
        );
      } on AppleHealthUnreadable {
        return;
      }
      if (series.routePoints.length < 2) continue;
      final rideStart = series.routePoints.vehicleRideStart(vehicleSpeed);
      if (rideStart == null) {
        await _markChecked(workout);
        continue;
      }
      final outing = series.until(rideStart);
      // Without distance samples the outing's distance is unknown, not zero.
      if (outing.distanceSamples.isEmpty) continue;
      await _endAt(rideStart, workout, outing);
    }
  }

  Future<void> _markChecked(CardioWorkout workout) => powerSync.execute(
    'UPDATE cardio_workouts SET recorded_ended_at = ended_at, '
    'recorded_duration_seconds = duration_seconds WHERE id = ?',
    [workout.id],
  );

  /// Rewrites the workout's totals from [outing] and drops what was derived
  /// from the whole recording. Totals Apple Health only gives for the whole
  /// recording (climb, METs, recovery, flights, cycling averages) are cleared.
  Future<void> _endAt(
    DateTime rideStart,
    CardioWorkout workout,
    CardioWorkoutSeries outing,
  ) async {
    final end = rideStart.toUtc().toIso8601String();
    final heartRates = [
      for (final sample in outing.heartRateSamples) sample.bpm,
    ];
    double? total(List<CardioQuantitySample> samples) => samples.isEmpty
        ? null
        : samples.fold<double>(0, (sum, sample) => sum + sample.value);
    await powerSync.writeTransaction((transaction) async {
      final eventRows = await transaction.getAll(
        'SELECT * FROM cardio_workout_events WHERE workout_id = ? '
        'ORDER BY occurred_at',
        [workout.id],
      );
      final events = eventRows.mapL(CardioWorkoutEvent.fromRow);
      await transaction.execute(
        '''
        UPDATE cardio_workouts SET
          recorded_ended_at = ended_at,
          recorded_duration_seconds = duration_seconds,
          ended_at = ?, duration_seconds = ?, distance_meters = ?,
          energy_kcal = ?, basal_energy_kcal = ?, step_count = ?,
          avg_heart_rate_bpm = ?, max_heart_rate_bpm = ?,
          min_heart_rate_bpm = ?, elevation_ascended_meters = NULL,
          average_mets = NULL, recovery_bpm = NULL, flights_climbed = NULL,
          estimated_effort_score = NULL, average_cycling_cadence_rpm = NULL,
          average_cycling_power_watts = NULL,
          average_cycling_speed_meters_per_second = NULL, updated_at = ?
        WHERE id = ?
        ''',
        [
          end,
          math.min(
            workout.durationSeconds,
            _movingSeconds(workout.startedAt, rideStart, events),
          ),
          total(outing.distanceSamples),
          total(outing.activeEnergySamples),
          total(outing.basalEnergySamples),
          total(outing.stepSamples),
          heartRates.isEmpty
              ? null
              : heartRates.reduce((sum, bpm) => sum + bpm) / heartRates.length,
          heartRates.isEmpty ? null : heartRates.reduce(math.max),
          heartRates.isEmpty ? null : heartRates.reduce(math.min),
          clock.now().toIso8601String(),
          workout.id,
        ],
      );
      for (final event in events) {
        if (!event.occurredAt.isBefore(rideStart)) {
          await transaction.execute(
            'DELETE FROM cardio_workout_events WHERE id = ?',
            [event.id],
          );
        } else if (event.endedAt?.isAfter(rideStart) == true) {
          await transaction.execute(
            'UPDATE cardio_workout_events SET ended_at = ? WHERE id = ?',
            [end, event.id],
          );
        }
      }
      await transaction.execute(
        'DELETE FROM cardio_best_efforts WHERE workout_id = ?',
        [workout.id],
      );
      await transaction.execute(
        'DELETE FROM cardio_computed_metrics WHERE id = ?',
        [workout.id],
      );
    });
    await storedRoute.replace(workout.id, outing.routePoints);
    _log.log('Removed a car ride from ${workout.id}, from $end.');
  }

  /// Time from start to [end] outside pauses.
  int _movingSeconds(
    DateTime startedAt,
    DateTime end,
    List<CardioWorkoutEvent> events,
  ) {
    var paused = Duration.zero;
    DateTime? pausedAt;
    for (final event in events) {
      if (!event.occurredAt.isBefore(end)) break;
      if (event.eventType == 'pause') pausedAt ??= event.occurredAt;
      if (event.eventType == 'resume' && pausedAt != null) {
        paused += event.occurredAt.difference(pausedAt);
        pausedAt = null;
      }
    }
    if (pausedAt != null) paused += end.difference(pausedAt);
    return (end.difference(startedAt) - paused).inSeconds;
  }
}

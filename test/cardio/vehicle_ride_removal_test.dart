import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/cardio_quantity_sample.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/cardio_workout_series.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
import 'package:workouts/services/repositories/stored_workout_route.dart';
import 'package:workouts/services/repositories/vehicle_ride_removal.dart';

import '../support/fake_health_kit_bridge.dart';

final _start = DateTime.utc(2026, 6, 1, 12);
const _walking = 1.3;
const _driving = 14.0;
const _degreesPerMeter = 1 / 111195;

/// One GPS point a second, heading north at each leg's speed.
List<CardioRoutePoint> _route(
  List<({int seconds, double speed})> legs, {
  Map<int, double> jumps = const {},
}) {
  var meters = 0.0;
  var second = 0;
  return [
    for (final leg in legs)
      for (var tick = 0; tick < leg.seconds; tick++, second++)
        CardioRoutePoint.fromHealthKit(
          workoutId: 'walk',
          pointIndex: second,
          latitude:
              29.6 +
              ((meters += leg.speed) + (jumps[second] ?? 0)) * _degreesPerMeter,
          longitude: -95.6,
          altitudeMeters: null,
          recordedAt: _start.add(Duration(seconds: second)),
        ),
  ];
}

class _RecordedSeries(final CardioWorkoutSeries series)
    extends FakeHealthKitBridge {
  @override
  Future<CardioWorkoutSeries> fetchCardioWorkoutSeries({
    required String workoutId,
    required String externalWorkoutId,
    required DateTime endedAt,
    int maxRoutePoints = 1500,
    bool includeRoute = true,
  }) async => series;
}

void main() {
  final walkSpeed = CardioType.outdoorWalk.vehicleSpeedMetersPerSecond!;

  group('where a car ride starts', () {
    test('is where walking pace gives way to driving', () {
      final rideStart = _route([
        (seconds: 600, speed: _walking),
        (seconds: 300, speed: _driving),
      ]).vehicleRideStart(walkSpeed);

      expect(rideStart!.difference(_start).inSeconds, closeTo(600, 5));
    });

    test('is found when the recording stops soon after pulling away', () {
      final rideStart = _route([
        (seconds: 600, speed: _walking),
        (seconds: 35, speed: 4.5),
      ]).vehicleRideStart(walkSpeed);

      expect(rideStart, isNotNull);
    });

    test('ignores a short jog and a single GPS jump', () {
      expect(
        _route(
          [
            (seconds: 300, speed: _walking),
            (seconds: 15, speed: 4.0),
            (seconds: 300, speed: _walking),
          ],
          jumps: {for (var second = 450; second < 615; second++) second: 400},
        ).vehicleRideStart(walkSpeed),
        isNull,
      );
    });

    test('leaves an outing that began in the car alone', () {
      expect(
        _route([
          (seconds: 200, speed: _driving),
          (seconds: 600, speed: _walking),
        ]).vehicleRideStart(walkSpeed),
        isNull,
      );
    });

    test('does not mistake running for driving', () {
      expect(
        _route([
          (seconds: 900, speed: 5.5),
        ]).vehicleRideStart(CardioType.outdoorRun.vehicleSpeedMetersPerSecond!),
        isNull,
      );
    });
  });

  group('a walk that ended in the car', () {
    late Directory emptySnapshot;
    late SqliteDatabase database;
    late CardioRepositoryPowerSync repository;

    final routePoints = _route([
      (seconds: 600, speed: _walking),
      (seconds: 300, speed: _driving),
    ]);
    final series = CardioWorkoutSeries(
      routePoints: routePoints,
      heartRateSamples: [
        for (var second = 0; second < 900; second += 10)
          CardioHeartRateSample.fromHealthKit(
            workoutId: 'walk',
            sampleIndex: second,
            timestamp: _start.add(Duration(seconds: second)),
            bpm: second < 610 ? 100 : 130,
          ),
      ],
      distanceSamples: [
        for (var second = 0; second < 900; second += 10)
          CardioQuantitySample.fromHealthKit(
            workoutId: 'walk',
            sampleIndex: second,
            startedAt: _start.add(Duration(seconds: second)),
            endedAt: _start.add(Duration(seconds: second + 10)),
            value: second < 600 ? 13 : 140,
          ),
      ],
    );

    setUp(() async {
      emptySnapshot = await Directory.systemTemp.createTemp('vehicle_ride');
      database = await RealDataSnapshot(emptySnapshot).openWith(schema);
      repository = CardioRepositoryPowerSync(database);
      await database.execute(
        'INSERT INTO cardio_workouts (id, external_workout_id, activity_type, '
        'started_at, ended_at, duration_seconds, distance_meters, '
        "elevation_ascended_meters) VALUES ('walk', 'health-walk', "
        "'outdoorWalk', ?, ?, 900, 4980, 21)",
        [
          _start.toIso8601String(),
          _start.add(const Duration(seconds: 900)).toIso8601String(),
        ],
      );
      await VehicleRideRemoval(
        powerSync: database,
        healthKit: _RecordedSeries(series),
        storedRoute: StoredWorkoutRoute(
          postgrestUrl: '',
          postgrestClient: MockClient(
            (_) async => throw StateError('no server in this test'),
          ),
        ),
      ).removeFromUncheckedWorkouts();
    });

    tearDown(() async {
      await database.close();
      await emptySnapshot.delete(recursive: true);
    });

    test('ends at the car, with the totals of the walk', () async {
      final CardioWorkout walk = (await repository.getWorkout('walk'))!;

      expect(walk.duration.inSeconds, closeTo(600, 5));
      expect(walk.distanceMeters, closeTo(780, 1));
      expect(walk.maxHeartRateBpm, 100);
      expect(walk.elevationAscendedMeters, isNull);
      expect(walk.removedCarRideCaption, startsWith('Car ride from '));
    });

    test('is not read from Apple Health again as a changed workout', () async {
      final stored = await repository.storedAppleHealthFingerprints();

      expect(stored.fingerprints.single.durationSeconds, 900);
      expect(
        stored.fingerprints.single.endedAt,
        _start.add(const Duration(seconds: 900)),
      );
    });
  });
}

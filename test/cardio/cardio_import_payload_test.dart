import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/cardio_import_payload.dart';
import 'package:workouts/models/cardio_type.dart';

void main() {
  group('CardioImportPayload.tryParse', () {
    test('accepts numeric values from native payloads in common shapes', () {
      final payload = CardioImportPayload.tryParse({
        'externalWorkoutId': 'workout-1',
        'activityType': 'elliptical',
        'startDate': '2026-05-09T10:00:00Z',
        'endDate': '2026-05-09T10:30:00Z',
        'durationSeconds': '1800',
        'distanceMeters': 1200,
        'energyKcal': '150.5',
        'avgHeartRateBpm': 125.2,
        'maxHeartRateBpm': '155',
        'routeAvailable': true,
        'sourceName': 'Apple Health',
        'routePoints': [
          {
            'lat': '30.1',
            'lng': -97.7,
            'altitudeMeters': '12.5',
            'timestamp': '2026-05-09T10:00:00Z',
          },
          {'lat': null, 'lng': -97.8},
        ],
        'heartRateSeries': [
          {'timestamp': '2026-05-09T10:00:01Z', 'bpm': '124.6'},
          {'timestamp': null, 'bpm': 130},
        ],
      });

      expect(payload, isNotNull);
      expect(payload!.activityType, CardioType.elliptical);
      expect(payload.durationSeconds, 1800);
      expect(payload.distanceMeters, 1200);
      expect(payload.energyKcal, 150.5);
      expect(payload.maxHeartRateBpm, 155);
      expect(payload.routePoints, hasLength(1));
      expect(payload.heartRateSamples.single.bpm, 125);
    });

    test('reads what an indoor bike measures', () {
      final indoorCycle = CardioImportPayload.tryParse({
        'externalWorkoutId': 'cycle-indoor',
        'activityType': 'indoorCycle',
        'startDate': '2026-05-09T10:00:00Z',
        'endDate': '2026-05-09T10:40:00Z',
        'durationSeconds': 2400,
        'distanceMeters': 18000,
        'indoorBikeDistanceMeters': 18000,
        'averageCyclingCadenceRpm': 68.2,
        'averageCyclingPowerWatts': 74.0,
        'averageCyclingSpeedMetersPerSecond': 5.92,
      });

      expect(indoorCycle!.activityType, CardioType.indoorCycle);
      expect(indoorCycle.indoorBikeDistanceMeters, 18000);
      expect(indoorCycle.averageCyclingCadenceRpm, 68.2);
      expect(indoorCycle.averageCyclingPowerWatts, 74.0);
      expect(indoorCycle.averageCyclingSpeedMetersPerSecond, 5.92);
    });

    test('reads GymKit summaries used on the workout detail page', () {
      final payload = CardioImportPayload.tryParse({
        'externalWorkoutId': 'startrac-elliptical',
        'activityType': 'elliptical',
        'startDate': '2026-09-01T10:00:00Z',
        'endDate': '2026-09-01T10:30:00Z',
        'durationSeconds': 1800,
        'distanceMeters': 2400,
        'machineLinked': true,
        'averageMets': 7.6,
        'fitnessMachineDurationSeconds': 1740,
        'crossTrainerDistanceMeters': 2400,
        'basalEnergyKcal': 18.2,
        'minHeartRateBpm': 98,
        'stepCount': 0,
        'flightsClimbed': 12,
      });

      expect(payload!.machineLinked, isTrue);
      expect(payload.averageMets, 7.6);
      expect(payload.fitnessMachineDurationSeconds, 1740);
      expect(payload.crossTrainerDistanceMeters, 2400);
      expect(payload.basalEnergyKcal, 18.2);
      expect(payload.minHeartRateBpm, 98);
      expect(payload.flightsClimbed, 12);
    });

    test('keeps one event per type and time', () {
      final payload = CardioImportPayload.tryParse({
        'externalWorkoutId': 'dup-events',
        'activityType': 'elliptical',
        'startDate': '2026-09-01T10:00:00Z',
        'endDate': '2026-09-01T10:30:00Z',
        'durationSeconds': 1800,
        'distanceMeters': 0,
        'events': [
          {
            'type': 'segment',
            'timestamp': '2026-08-19T19:13:21Z',
            'endTimestamp': '2026-08-19T19:13:21Z',
          },
          {
            'type': 'segment',
            'timestamp': '2026-08-19T19:13:21Z',
            'endTimestamp': '2026-08-19T19:20:00Z',
          },
        ],
      });

      expect(payload!.events, hasLength(1));
      expect(payload.events.single.endedAt, '2026-08-19T19:20:00Z');
    });

    test('returns null when required identifiers are missing', () {
      expect(CardioImportPayload.tryParse({'startDate': 'x'}), isNull);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/same_type_workout_comparison.dart';

CardioWorkout _workout(int day, {CardioType type = CardioType.indoorCycle}) =>
    CardioWorkout(
      id: '${type.name}-$day',
      externalWorkoutId: '${type.name}-$day',
      activityType: type,
      startedAt: DateTime.utc(2026, 11, day, 10),
      endedAt: DateTime.utc(2026, 11, day, 10, 12),
      durationSeconds: 600 + day * 30,
      distanceMeters: 4000.0 + day * 150,
      averageHeartRateBpm: 100.0 + day * 4,
      averageMets: 5.5 + day * 0.2,
      routeAvailable: false,
      sourceName: 'Apple Health',
    );

/// Compares the ride of [day] with one ride on each of [days], newest first.
SameTypeWorkoutComparison _comparison(int day, {required int days}) =>
    SameTypeWorkoutComparison.fromCatalog(
      thisWorkout: _workout(day),
      catalog: [for (var other = days; other >= 1; other--) _workout(other)],
    );

void main() {
  test('compares with the ten nearest of the same type, oldest first', () {
    for (final (day, days, firstDay, lastDay) in [
      (15, 30, 10, 20),
      (30, 30, 20, 30),
      (1, 30, 1, 11),
      (28, 30, 20, 30),
      (2, 6, 1, 6),
    ]) {
      expect(
        _comparison(day, days: days).peers.map((peer) => peer.startedAt.day),
        [for (var peer = firstDay; peer <= lastDay; peer++) peer],
        reason: 'day $day of $days',
      );
    }
  });

  test('leaves out other types, and a workout alone has no peers', () {
    final comparison = SameTypeWorkoutComparison.fromCatalog(
      thisWorkout: _workout(1),
      catalog: [
        _workout(1),
        _workout(2, type: CardioType.elliptical),
      ],
    );
    expect(comparison.hasPeers, isFalse);
  });

  test('includes this workout before the catalog has loaded it', () {
    final comparison = SameTypeWorkoutComparison.fromCatalog(
      thisWorkout: _workout(5),
      catalog: [_workout(1)],
    );
    expect(comparison.peers.map((peer) => peer.startedAt.day), [1, 5]);
  });
}

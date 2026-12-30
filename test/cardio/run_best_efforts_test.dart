import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/distance_bucket.dart';

/// A route due east along the equator with a point every 111 meters, one per
/// entry of [secondsAtPoint]. A null has no timestamp.
List<CardioRoutePoint> _route(List<int?> secondsAtPoint) => [
  for (final (index, seconds) in secondsAtPoint.indexed)
    CardioRoutePoint(
      id: 'point-$index',
      workoutId: 'run',
      pointIndex: index,
      latitude: 0,
      longitude: index * 0.001,
      recordedAt: seconds == null
          ? null
          : DateTime(2026, 3).add(Duration(seconds: seconds)),
    ),
];

Map<DistanceBucket, double> _bestSeconds(List<int?> secondsAtPoint) => {
  for (final effort in _route(secondsAtPoint).bestEfforts)
    effort.bucket: effort.elapsedSeconds,
};

void main() {
  test('only distances the run covered get a best effort', () {
    expect(_bestSeconds([0, 30, 60, 90]), isEmpty);
    expect(_bestSeconds([0, 30, 60, 90, 120]), {
      DistanceBucket.fourHundredMeters: 120,
    });
    final longRun = _bestSeconds([
      for (var point = 0; point < 26; point++) point * 20,
    ]);
    expect(longRun, contains(DistanceBucket.oneMile));
    expect(longRun, isNot(contains(DistanceBucket.fiveK)));
  });

  test('the fastest stretch counts, not the first', () {
    expect(_bestSeconds([0, 60, 120, 180, 240, 250, 260, 270, 280]), {
      DistanceBucket.fourHundredMeters: 40,
      DistanceBucket.halfMile: 280,
    });
  });

  test('points without a time are skipped', () {
    expect(_bestSeconds([null, null]), isEmpty);
    expect(
      _bestSeconds([0, null, 60, 90, 120])[DistanceBucket.fourHundredMeters],
      120,
    );
  });
}

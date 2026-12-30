import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';

void main() {
  final RealDataSnapshot snapshot = RealDataSnapshot.ofPackageUnderTest();
  final ridesByOuting = <String, Duration?>{};

  setUpAll(() async {
    if (snapshot.skipReasonUntilExported != null) return;
    final realDatabase = await snapshot.openWith(schema);
    final workoutRows = await realDatabase.getAll(
      'SELECT id, activity_type, started_at, ended_at, recorded_ended_at '
      'FROM cardio_workouts',
    );
    for (final workoutRow in workoutRows) {
      final vehicleSpeed = CardioType.fromDbKey(
        workoutRow['activity_type'] as String,
      ).vehicleSpeedMetersPerSecond;
      final routeRows = await realDatabase.getAll(
        'SELECT * FROM cardio_route_points WHERE workout_id = ?',
        [workoutRow['id']],
      );
      if (vehicleSpeed == null || routeRows.isEmpty) continue;
      final rideStart = routeRows
          .map(CardioRoutePoint.fromRow)
          .toList()
          .vehicleRideStart(vehicleSpeed);
      final startedAt = DateTime.parse(workoutRow['started_at'] as String);
      final outingKey = startedAt.toUtc().toIso8601String().substring(0, 10);
      final foundAfter = rideStart?.difference(startedAt);
      // The app cuts a ride it finds, so an exported walk may already end there.
      final recordedEnd = workoutRow['recorded_ended_at'] as String?;
      final endedAt = DateTime.parse(workoutRow['ended_at'] as String);
      final isAlreadyCut =
          recordedEnd != null && endedAt.isBefore(DateTime.parse(recordedEnd));
      ridesByOuting[outingKey] ??=
          foundAfter ?? (isAlreadyCut ? endedAt.difference(startedAt) : null);
    }
    await realDatabase.close();
  });

  test('the known car rides are found where they begin', () {
    for (final entry in ridesByOuting.entries) {
      if (entry.value != null) printOnFailure('${entry.key}: ${entry.value}');
    }
    // Minutes into each recording, read off its speed by hand.
    const knownRides = {'2026-07-28': 20, '2026-10-21': 15, '2026-12-28': 12};
    for (final ride in knownRides.entries) {
      if (!ridesByOuting.containsKey(ride.key)) continue;
      expect(ridesByOuting[ride.key]?.inMinutes, ride.value, reason: ride.key);
    }
    expect(
      ridesByOuting.entries
          .where((entry) => entry.value != null)
          .map((entry) => entry.key)
          .where((day) => day.compareTo('2026-12-28') <= 0),
      everyElement(isIn(knownRides.keys)),
    );
  }, skip: snapshot.skipReasonUntilExported != null);
}

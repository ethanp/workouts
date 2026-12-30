import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/cardio_session_verdict.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';

CardioSessionVerdict _verdict({
  CardioType type = CardioType.outdoorWalk,
  HrZoneTime zoneTime = HrZoneTime.zero,
}) => CardioSessionVerdict.fromWorkout(
  CardioWorkout(
    id: 'workout',
    externalWorkoutId: 'workout',
    activityType: type,
    startedAt: DateTime.utc(2026, 9, 1, 10),
    endedAt: DateTime.utc(2026, 9, 1, 10, 30),
    durationSeconds: 1800,
    distanceMeters: 3218.7,
    routeAvailable: false,
    sourceName: 'Apple Health',
    zoneTime: zoneTime,
    averageMets: 7.6,
    flightsClimbed: 18,
    stepCount: 2400,
  ),
);

void main() {
  test('time in zones decides what the workout was for', () {
    for (final (zoneTime, aerobicJob) in const [
      (
        HrZoneTime(zone1: 600, zone2: 1200, zone3: 120),
        CardioAerobicJob.easyAerobic,
      ),
      (
        HrZoneTime(zone2: 400, zone3: 800, zone4: 100),
        CardioAerobicJob.steadyAerobic,
      ),
      (
        HrZoneTime(zone2: 300, zone4: 400, zone5: 200),
        CardioAerobicJob.hardAerobic,
      ),
      (HrZoneTime.zero, CardioAerobicJob.unknown),
    ]) {
      expect(_verdict(zoneTime: zoneTime).aerobicJob, aerobicJob);
    }
  });

  test('each type leads with the work it measures', () {
    final walk = _verdict().primaryWork;
    expect(walk.headline, contains('mi'));
    expect(walk.supporting, contains('/mi'));

    for (final machine in [CardioType.elliptical, CardioType.indoorCycle]) {
      final work = _verdict(type: machine).primaryWork;
      expect(work.headline, contains('mi'));
      expect(work.supporting, '7.6 METs');
    }

    final stairs = _verdict(type: CardioType.stairClimbing).primaryWork;
    expect(stairs.headline, '18 flights');
    expect(stairs.supporting, '2400 steps');
  });
}

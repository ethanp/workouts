import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/timestamped_heart_rate.dart';

/// Zone time for one sample per entry of [bpmReadings], [secondsApart].
HrZoneTime _zoneTime(List<int> bpmReadings, {int secondsApart = 10}) =>
    HrZoneTime.fromSamples([
      for (final (index, bpm) in bpmReadings.indexed)
        TimestampedHeartRate(
          timestamp: DateTime(2026)
              .add(Duration(seconds: index * secondsApart)),
          bpm: bpm,
        ),
    ]);

void main() {
  test('each zone starts at its own heart rate', () {
    for (final (bpm, secondsByZone) in [
      (92, [0, 0, 0, 0, 0]),
      (93, [10, 0, 0, 0, 0]),
      (114, [10, 0, 0, 0, 0]),
      (115, [0, 10, 0, 0, 0]),
      (145, [0, 10, 0, 0, 0]),
      (146, [0, 0, 10, 0, 0]),
      (163, [0, 0, 0, 10, 0]),
      (176, [0, 0, 0, 0, 10]),
    ]) {
      expect(_zoneTime([bpm, bpm]).asList, secondsByZone, reason: '$bpm bpm');
    }
  });

  test('a reading lasts until the next one, which may be in another zone', () {
    expect(_zoneTime([120, 120, 165, 115, 80]).asList, [0, 30, 0, 10, 0]);
  });

  test('a dropout counts for at most 30 seconds', () {
    expect(_zoneTime([150, 150], secondsApart: 300).zone3, 30);
  });

  test('one reading alone has no duration', () {
    expect(_zoneTime([120]), HrZoneTime.zero);
  });

  test('cardio minutes weigh each zone by its effort', () {
    const minuteInEach = HrZoneTime(
      zone1: 60,
      zone2: 60,
      zone3: 60,
      zone4: 60,
      zone5: 60,
    );
    expect(minuteInEach.cardioMinutes, 0.5 + 1 + 1.25 + 1.5 + 2);
    expect(const HrZoneTime(zone5: 90).cardioMinutes, 3);
  });
}

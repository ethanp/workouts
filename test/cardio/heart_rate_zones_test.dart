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

  test('a minute counts by its exact heart rate, on a line between the zone '
      'midpoints', () {
    for (final (bpm, worth) in [
      (92, 0.0),
      (93, 0.5),
      (103, 0.5),
      (130, 1.0),
      (142, 1.125),
      (154, 1.25),
      (169, 1.5),
      (181, 2.0),
      (200, 2.0),
    ]) {
      expect(HrZone.effortWeightAt(bpm), closeTo(worth, 1e-9), reason: '$bpm');
    }
    for (var bpm = 94; bpm <= 200; bpm++) {
      final step = HrZone.effortWeightAt(bpm) - HrZone.effortWeightAt(bpm - 1);
      expect(step, inInclusiveRange(0, 0.05), reason: 'no jump at $bpm bpm');
    }
  });

  test('Cardio points tell apart heart rates in the same zone', () {
    final easy = _zoneTime(List.filled(61, 116));
    final hard = _zoneTime(List.filled(61, 144));
    expect(easy.zone2, 600);
    expect(hard.zone2, 600);
    expect(easy.cardioPoints, 7);
    expect(hard.cardioPoints, 11);
    expect((easy + hard).cardioPoints, 19);
  });

  test('the cardio points of the zones add up to the workout\'s', () {
    double sumOverZones(HrZoneTime zoneTime) => HrZone.values.fold(
      0,
      (seconds, zone) => seconds + zoneTime.weightedCardioSecondsIn(zone),
    );
    for (final zoneTime in [
      _zoneTime([100, 100, 118, 140, 150, 170, 180, 90]),
      const HrZoneTime(zone1: 430, zone2: 146, zone4: 20),
      _zoneTime([80, 80]),
      HrZoneTime.zero,
    ]) {
      expect(
        sumOverZones(zoneTime),
        closeTo(zoneTime.weightedCardioSeconds, 1e-6),
      );
    }
    const zoneTotalsOnly = HrZoneTime(zone1: 430, zone2: 146);
    expect(zoneTotalsOnly.weightedCardioSecondsIn(HrZone.zone1), 215);
    expect(zoneTotalsOnly.weightedCardioSecondsIn(HrZone.zone2), 146);
  });

  test('with only zone totals, each zone counts as at its midpoint', () {
    const minuteInEach = HrZoneTime(
      zone1: 60,
      zone2: 60,
      zone3: 60,
      zone4: 60,
      zone5: 60,
    );
    const seconds = 60 * (0.5 + 1 + 1.25 + 1.5 + 2);
    expect(minuteInEach.weightedCardioSeconds, seconds);
    final exact = _zoneTime([130, 130], secondsApart: 20);
    expect((minuteInEach + exact).weightedCardioSeconds, seconds + 20);
  });
}

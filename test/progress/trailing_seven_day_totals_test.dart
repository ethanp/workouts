import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';
import 'package:workouts/features/history/charts/trailing_seven_day_totals.dart';
import 'package:workouts/models/activity_calendar_day.dart';
import 'package:workouts/models/hr_zone_time.dart';

/// Points up to [endDate] from cardio [minutesByDay].
List<RollingDailyPoint> _points(
  Map<DateTime, int> minutesByDay, {
  required DateTime endDate,
  Map<DateTime, double> likelyUnrecordedByDay = const {},
}) => const TrailingSevenDayTotals().build(
  days: [
    for (final MapEntry(key: date, value: minutes) in minutesByDay.entries)
      ActivityCalendarDay(
        date: date,
        outdoorRunDistanceMeters: 0,
        totalCardioDurationSeconds: minutes * 60,
        cardioZoneTime: HrZoneTime(zone2: minutes * 60),
        cardioHasHrData: true,
        cardioCount: 1,
        totalSessionDurationSeconds: 0,
        sessionZoneTime: HrZoneTime.zero,
        sessionCount: 0,
      ),
  ],
  endDate: endDate,
  dailyValue: (day) => day.cardioZoneTime.weightedCardioSeconds / 60,
  likelyUnrecordedByDay: likelyUnrecordedByDay,
  smallestShortfallThatMisleads: 15,
);

extension on List<RollingDailyPoint> {
  RollingDailyPoint on(DateTime day) => firstWhere(
    (point) =>
        (point.date.year, point.date.month, point.date.day) ==
        (day.year, day.month, day.day),
  );
}

void main() {
  test('no days means no points', () {
    expect(_points({}, endDate: DateTime(2026, 1, 20)), isEmpty);
  });

  test('a day counts for seven days, itself included', () {
    final points = _points({
      DateTime(2026, 1, 5): 60,
      DateTime(2026, 1, 7): 20,
    }, endDate: DateTime(2026, 1, 20));

    expect(points.on(DateTime(2026, 1, 5)).rollingValue, 60);
    expect(points.on(DateTime(2026, 1, 11)).rollingValue, 80);
    expect(points.on(DateTime(2026, 1, 12)).rollingValue, 20);
    expect(points.on(DateTime(2026, 1, 14)).rollingValue, 0);
  });

  test('smoothing keeps a steady level and flattens a lone spike', () {
    final steady = _points({
      for (var day = 1; day <= 25; day++) DateTime(2026, 1, day): 10,
    }, endDate: DateTime(2026, 1, 25));
    expect(steady.on(DateTime(2026, 1, 20)).smoothedValue, 70);

    final spike = _points({
      DateTime(2026, 1, 10): 70,
    }, endDate: DateTime(2026, 1, 31));
    expect(
      spike.on(DateTime(2026, 1, 13)).smoothedValue,
      allOf(greaterThan(0), lessThan(70)),
    );
  });

  test('days stay aligned across both clock changes', () {
    final spring = _points({
      DateTime(2026, 2, 1): 30,
      DateTime(2026, 3, 20): 60,
    }, endDate: DateTime(2026, 3, 25));
    expect(spring.on(DateTime(2026, 3, 22)).rollingValue, 60);

    final fall = _points({
      DateTime(2025, 10, 1): 30,
      DateTime(2025, 11, 10): 60,
    }, endDate: DateTime(2025, 11, 15));
    expect(fall.on(DateTime(2025, 11, 12)).rollingValue, 60);
  });

  test('a small gap leaves the trend as it reads, a large one does not', () {
    final steady = {
      for (var day = 1; day <= 31; day++) DateTime(2026, 1, day): 20,
    };
    List<RollingDailyPoint> withGapOf(double likelyMinutes) => _points(
      steady,
      endDate: DateTime(2026, 1, 31),
      likelyUnrecordedByDay: {DateTime(2026, 1, 15): likelyMinutes},
    );

    final small = withGapOf(6);
    expect(small.where((point) => point.trendReadsTooLow), isEmpty);
    expect(small.on(DateTime(2026, 1, 15)).totalIsIncomplete, isTrue);
    expect(small.on(DateTime(2026, 1, 15)).smoothedValue, 140);

    final large = withGapOf(45);
    expect(large.on(DateTime(2026, 1, 18)).trendReadsTooLow, isTrue);
    expect(large.on(DateTime(2026, 1, 5)).trendReadsTooLow, isFalse);
    expect(large.on(DateTime(2026, 1, 28)).trendReadsTooLow, isFalse);
  });

  test('several small gaps close together add up', () {
    final points = _points(
      {for (var day = 1; day <= 31; day++) DateTime(2026, 1, day): 20},
      endDate: DateTime(2026, 1, 31),
      likelyUnrecordedByDay: {
        for (var day = 13; day <= 17; day++) DateTime(2026, 1, day): 6,
      },
    );

    expect(points.on(DateTime(2026, 1, 18)).trendReadsTooLow, isTrue);
  });
}


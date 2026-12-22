import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/history/activity_calendar.dart';
import 'package:workouts/models/activity_calendar_day.dart';
import 'package:workouts/models/hr_zone_time.dart';

final _date = DateTime(2026, 9, 8);

ActivityCalendarDay _day({
  HrZoneTime cardioZoneTime = HrZoneTime.zero,
  double outdoorRunDistanceMeters = 0,
  int cardioCount = 0,
  int sessionCount = 0,
}) => ActivityCalendarDay(
  date: _date,
  outdoorRunDistanceMeters: outdoorRunDistanceMeters,
  totalCardioDurationSeconds: cardioCount * 1800,
  cardioZoneTime: cardioZoneTime,
  cardioHasHrData: cardioZoneTime != HrZoneTime.zero,
  cardioCount: cardioCount,
  totalSessionDurationSeconds: sessionCount * 3600,
  sessionZoneTime: HrZoneTime.zero,
  sessionCount: sessionCount,
);

double _intensity(ActivityCalendarDay day) =>
    (AerobicLoadCalendar.day(_date, day).visual as ECalendarDayMeasuredHeat)
        .intensity;

void main() {
  const twentyMinutes = HrZoneTime(zone2: 20 * 60);

  test('only cardio minutes set how dark a day is', () {
    final cardioOnly = _day(cardioZoneTime: twentyMinutes, cardioCount: 1);
    final withRunAndStrength = _day(
      cardioZoneTime: twentyMinutes,
      cardioCount: 1,
      outdoorRunDistanceMeters: 20000,
      sessionCount: 1,
    );
    final fullDay = _day(
      cardioZoneTime: const HrZoneTime(zone2: 46 * 60),
      cardioCount: 1,
    );

    expect(_intensity(cardioOnly), _intensity(withRunAndStrength));
    expect(_intensity(cardioOnly), inExclusiveRange(0, 1));
    expect(_intensity(fullDay), 1);
  });

  test('a day without heart rate is recorded, not shown as zero', () {
    for (final day in [_day(cardioCount: 1), _day(sessionCount: 1)]) {
      expect(
        AerobicLoadCalendar.day(_date, day).visual,
        isA<ECalendarDayRecordedWithoutMeasure>(),
      );
    }
  });

  test('a week adds up its cardio minutes and active days', () {
    final week = AerobicLoadCalendar.week(DateTime(2026, 9, 7), {
      _date: _day(cardioZoneTime: twentyMinutes, cardioCount: 1),
      DateTime(2026, 9, 9): _day(sessionCount: 1),
    });
    expect(week.activeDays, 2);
    expect(week.measureCaption, '20m');
  });
}

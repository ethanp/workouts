import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';
import 'package:workouts/models/activity_calendar_day.dart';

class const TrailingSevenDayTotals() {
  /// One point per day from the first active day through [endDate].
  ///
  /// [likelyUnrecordedByDay] holds the days with something unmeasured and what
  /// each is probably short by. Any such day makes the totals it falls in
  /// incomplete. The trend is marked only where the shortfalls, smoothed like
  /// the line itself, would raise it by [smallestShortfallThatMisleads] or more.
  List<RollingDailyPoint> build({
    required List<ActivityCalendarDay> days,
    required DateTime endDate,
    required double Function(ActivityCalendarDay day) dailyValue,
    Map<DateTime, double> likelyUnrecordedByDay = const {},
    double smallestShortfallThatMisleads = double.infinity,
  }) {
    final activeDays = days.where((day) => day.hasActivity).toList();
    List<ETrailingSevenDaySmoothedPoint> totalsOf(
      double Function(ActivityCalendarDay day) quantity,
    ) => ETrailingSevenDaySmoothedTotals.of(
      activeDays.map(
        (day) => EDailyQuantity(
          date: day.date.startOfDay,
          quantity: quantity(day),
        ),
      ),
      through: endDate,
    );

    final recorded = totalsOf(dailyValue);
    final likely = totalsOf(
      (day) =>
          dailyValue(day) + (likelyUnrecordedByDay[day.date.startOfDay] ?? 0),
    );

    return [
      for (final (index, point) in recorded.indexed)
        RollingDailyPoint(
          date: point.date,
          rollingValue: point.trailingTotal,
          smoothedValue: point.smoothedTotal,
          totalIsIncomplete: Iterable.generate(
            ETrailingSevenDaySmoothedTotals.windowDays,
            (daysBack) => point.date.shiftedByDays(-daysBack),
          ).any(likelyUnrecordedByDay.containsKey),
          trendReadsTooLow:
              likely[index].smoothedTotal - point.smoothedTotal >=
              smallestShortfallThatMisleads,
        ),
    ];
  }
}

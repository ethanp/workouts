import 'dart:math' as math;

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';
import 'package:workouts/models/activity_calendar_day.dart';

class const TrailingSevenDayTotals() {
  List<RollingDailyPoint> build({
    required List<ActivityCalendarDay> days,
    required DateTime endDate,
    required double Function(ActivityCalendarDay day) dailyValue,
    Set<DateTime> unmeasuredDays = const {},
  }) {
    final observed = <EDailyQuantity>[];
    for (final activityDay in days) {
      if (!activityDay.hasActivity) continue;
      observed.add(
        EDailyQuantity(
          date: activityDay.date.startOfDay,
          quantity: dailyValue(activityDay),
        ),
      );
    }

    final totals = ETrailingSevenDaySmoothedTotals.of(
      observed,
      through: endDate,
    );
    final incomplete = [
      for (final total in totals)
        Iterable.generate(
          ETrailingSevenDaySmoothedTotals.windowDays,
          (daysBack) => total.date.shiftedByDays(-daysBack),
        ).any(unmeasuredDays.contains),
    ];
    const smoothingReach =
        ETrailingSevenDaySmoothedTotals.smoothingPasses *
        ETrailingSevenDaySmoothedTotals.smoothingHalfWindow;

    return [
      for (final (index, point) in totals.indexed)
        RollingDailyPoint(
          date: point.date,
          rollingValue: point.trailingTotal,
          smoothedValue: point.smoothedTotal,
          totalIsIncomplete: incomplete[index],
          trendIsIncomplete: incomplete
              .sublist(
                math.max(0, index - smoothingReach),
                math.min(incomplete.length, index + smoothingReach + 1),
              )
              .contains(true),
        ),
    ];
  }
}

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/activity_calendar_day.dart';

/// The aerobic-load calendar card. It shows the most recent weeks side by
/// side, ending at the current week; earlier weeks are reached by scrolling
/// right to left inside the card.
class const ActivityCalendar({
  required final Map<DateTime, ActivityCalendarDay> activityData,
  required final void Function(DateTime date) onDateSelected,
  required final DateTime today,

  /// Days with a cardio workout that recorded no heart rate.
  final Set<DateTime> daysMissingHeartRate = const {},
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.border),
      ),
      padding: const EdgeInsets.all(ELayout.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Activity calendar', style: EText.sectionTitle),
          ELayout.vSpace.sm,
          EHeatmapLegend(scale: AerobicLoadCalendar.scale),
          ELayout.vSpace.xs,
          Text(
            '${AerobicLoadCalendar.strengthMark} strength session · '
            '? cardio without heart rate, minutes unknown',
            style: EText.caption.inChartFont.copyWith(color: EColors.textMuted),
          ),
          ELayout.vSpace.md,
          _weeks(),
        ],
      ),
    );
  }

  Widget _weeks() {
    if (activityData.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(ELayout.spaceXl),
        child: Center(child: Text('No activity yet', style: EText.caption)),
      );
    }

    final oldest = activityData.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    return EWeekColumnCalendar<DateTime>(
      firstVisibleDate: oldest,
      lastVisibleDate: today,
      today: today,
      presentationFor: (date) => AerobicLoadCalendar.day(
        date,
        activityData[date.startOfDay],
        missesHeartRate: daysMissingHeartRate.contains(date.startOfDay),
      ),
      weekPresentation: (weekMonday) => AerobicLoadCalendar.week(
        weekMonday,
        activityData,
        daysMissingHeartRate: daysMissingHeartRate,
      ),
      onDaySelected: (day) => onDateSelected(day.date),
    );
  }
}

abstract final class AerobicLoadCalendar() {
  static final scale = EFixedThresholdHeatmapScale(
    legendTitle: 'Zone 2 minutes, higher heart rates counting for more',
    bands: const [
      EHeatmapBand(upperBound: 0, caption: '0'),
      EHeatmapBand(upperBound: 15, caption: '1–15m'),
      EHeatmapBand(upperBound: 30, caption: '16–30m'),
      EHeatmapBand(upperBound: 45, caption: '31–45m'),
      EHeatmapBand(upperBound: double.infinity, caption: '46m+'),
    ],
  );

  /// Set beside the day number: the calendar's marker corner is where long
  /// minute counts already sit.
  static const strengthMark = '●';

  /// [missesHeartRate] says one of several workouts that day has none; a day
  /// with none at all is known from [entry].
  static ECalendarDayPresentation<DateTime> day(
    DateTime date,
    ActivityCalendarDay? entry, {
    bool missesHeartRate = false,
  }) {
    final day = date.startOfDay;
    if (entry == null || !entry.hasActivity) {
      return ECalendarDayPresentation(
        date: day,
        id: day,
        semanticsLabel: 'No activity',
        visual: const ECalendarDayEmpty(),
      );
    }

    final dayNumber = entry.hasStrength ? '${day.day} $strengthMark' : null;
    final minutesUnknown =
        entry.hasCardio && (missesHeartRate || !entry.cardioHasHrData);

    if (!entry.cardioHasHrData) {
      return ECalendarDayPresentation(
        date: day,
        id: day,
        semanticsLabel: _recordedWithoutMeasureLabel(entry),
        visual: const ECalendarDayRecordedWithoutMeasure(),
        primaryLabel: dayNumber,
        secondaryLabel: minutesUnknown ? '?' : null,
      );
    }

    final zoneTwoMinutes = entry.cardioZoneTime.zoneTwoEquivalentMinutes;
    return ECalendarDayPresentation(
      date: day,
      id: day,
      semanticsLabel: minutesUnknown
          ? 'At least $zoneTwoMinutes Zone 2 minutes'
          : '$zoneTwoMinutes Zone 2 minutes',
      visual: ECalendarDayMeasuredHeat(
        intensity: scale.intensityFor(zoneTwoMinutes),
      ),
      primaryLabel: dayNumber,
      secondaryLabel: minutesUnknown
          ? '${zoneTwoMinutes}m?'
          : '${zoneTwoMinutes}m',
    );
  }

  static ECalendarPeriodPresentation week(
    DateTime weekMonday,
    Map<DateTime, ActivityCalendarDay> activityData, {
    Set<DateTime> daysMissingHeartRate = const {},
  }) {
    var activeDays = 0;
    var periodZoneTwoMinutes = 0.0;
    var minutesUnknown = false;
    for (var offset = 0; offset < DateTime.daysPerWeek; offset++) {
      final date = weekMonday.shiftedByDays(offset);
      final entry = activityData[date];
      if (entry == null || !entry.hasActivity) continue;
      activeDays++;
      if (entry.cardioHasHrData) {
        periodZoneTwoMinutes +=
            entry.cardioZoneTime.zoneTwoEquivalentSeconds / 60;
      }
      if (entry.hasCardio &&
          (!entry.cardioHasHrData || daysMissingHeartRate.contains(date))) {
        minutesUnknown = true;
      }
    }
    final known = periodZoneTwoMinutes > 0
        ? '${periodZoneTwoMinutes.round()}m'
        : null;
    return ECalendarPeriodPresentation(
      activeDays: activeDays,
      measureCaption: minutesUnknown ? '${known ?? ''}?' : known,
    );
  }

  static String _recordedWithoutMeasureLabel(ActivityCalendarDay entry) {
    if (entry.hasCardio && entry.hasStrength) {
      return 'Cardio and strength recorded without heart-rate measure';
    }
    if (entry.hasCardio) return 'Cardio recorded without heart-rate measure';
    return 'Strength recorded';
  }
}

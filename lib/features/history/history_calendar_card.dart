import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/history/activity_calendar.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/history/day_detail_sheet.dart';

class const HistoryCalendarCard() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(activityCalendarDaysProvider)
        .when(
          data: (days) => SelectionContainer.disabled(
            child: ActivityCalendar(
              activityData: {for (final day in days) day.date: day},
              onDateSelected: (date) => _showDayDetail(context, date),
            ),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text(
              'Unable to load calendar: $error',
              style: EText.body.medium.copyWith(color: EColors.danger),
            ),
          ),
        );
  }

  void _showDayDetail(BuildContext context, DateTime date) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => DayDetailSheet(date: date),
    );
  }
}

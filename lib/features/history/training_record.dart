import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';
import 'package:workouts/features/history/activity_list/empty_activity_placeholder.dart';
import 'package:workouts/features/history/activity_list/recent_activity_list.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/history/charts/history_chart_carousel.dart';
import 'package:workouts/features/history/history_calendar_card.dart';

/// Everything that was done: the charts, the calendar and the past sessions
/// and cardio. With nothing recorded, only how to start.
class const TrainingRecord() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool nothingRecorded =
        ref.watch(activityListProvider).value?.isEmpty ?? false;
    if (nothingRecorded) return _howToStart(ref);
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceLg,
      children: [
        HistoryChartCarousel(),
        HistoryCalendarCard(),
        RecentActivityList(),
      ],
    );
  }

  Widget _howToStart(WidgetRef ref) {
    final bool databaseReady = ref.watch(powerSyncDatabaseProvider).hasValue;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXl),
      child: EmptyActivityPlaceholder(
        onImport: databaseReady
            ? () => ref
                  .read(cardioImportControllerProvider.notifier)
                  .importRecentWorkouts()
            : null,
      ),
    );
  }
}

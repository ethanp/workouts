import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../history/activity_provider.dart';
import 'cardio_import_controller.dart';

part 'cardio_metrics_backfill.g.dart';

/// Fills zone minutes for workouts that do not yet have an expanded
/// heart-rate sample count or exactly weighed Zone 2 minutes. Apple Health sync awaits the same pass before
/// it reports done.
@riverpod
Future<void> cardioMetricsBackfill(Ref ref) async {
  if (!Platform.isIOS) return;
  final AsyncValue<CardioImportProgress> importAsync = ref.watch(
    cardioImportControllerProvider,
  );
  if (importAsync.isLoading || importAsync.hasError) return;
  if (importAsync.value?.inProgress ?? false) return;
  if (ref.watch(powerSyncDatabaseProvider).value == null) return;
  await ref.read(metricsBackfillControllerProvider.notifier).runBackfill();
}

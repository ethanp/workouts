import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';
import 'package:workouts/features/history/activity_provider.dart';

/// The strip under the header while cardio syncs from Apple Health or its
/// heart-rate zones are computed; nothing otherwise.
class const AppleHealthImportStatus() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final importAsync = ref.watch(cardioImportControllerProvider);
    // Riverpod 3.x's state-error transition auto-applies copyWithPrevious,
    // so `importAsync.value` returns the prior loading data after a failure.
    // Drop back to idle on error so this banner doesn't stay stuck on
    // "Requesting Apple Health access…" forever — the global error banner
    // and the Settings Apple Health card surface the actual failure.
    final importProgress =
        (importAsync.hasError ? null : importAsync.value) ??
        const CardioImportProgress.idle();
    final MetricsBackfillStatus backfillStatus = ref.watch(
      metricsBackfillControllerProvider,
    );
    if (importProgress.inProgress || importProgress.completedAt != null) {
      return ImportProgressBanner(importProgress: importProgress);
    }
    if (backfillStatus.inProgress) {
      return _zoneComputeStatus(backfillStatus.label);
    }
    return const SizedBox.shrink();
  }

  Widget _zoneComputeStatus(String label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      color: EColors.backgroundLift,
      child: Text(
        label.isEmpty ? 'Computing heart-rate zones…' : label,
        style: EText.caption.copyWith(color: EColors.textTertiary),
      ),
    );
  }
}

class const ImportProgressBanner({
  required final CardioImportProgress importProgress,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      color: EColors.backgroundLift,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sync from Apple Health', style: EText.sectionTitle),
          ELayout.vSpace.xs,
          _statusText(),
          if (importProgress.inProgress) ...[
            ELayout.vSpace.sm,
            if (importProgress.totalWorkouts > 0)
              _progressBar()
            else
              const LinearProgressIndicator(minHeight: 6),
          ],
        ],
      ),
    );
  }

  Widget _statusText() => Text(
    importProgress.status.isNotEmpty ? importProgress.status : 'Pulls new and changed cardio from Apple Health. Already stored workouts stay put.',
    style: EText.caption.copyWith(color: EColors.textTertiary),
  );

  Widget _progressBar() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${importProgress.processedWorkouts}/${importProgress.totalWorkouts}',
        style: EText.caption.copyWith(
          color: EColors.textSecondary,
          fontWeight: EText.emphasisWeight,
        ),
      ),
      ELayout.vSpace.xs,
      ClipRRect(
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
        child: Container(
          height: 6,
          color: EColors.surface,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: importProgress.progressFraction.clamp(0.0, 1.0),
            child: Container(color: EColors.accent),
          ),
        ),
      ),
    ],
  );
}

import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/history/apple_health_sync_button.dart';

/// Apple Health catalog sync. Heart-rate zones are computed before sync
/// reports done.
class const AppleHealthSyncTile() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final importAsync = ref.watch(cardioImportControllerProvider);
    final importProgress =
        importAsync.value ?? const CardioImportProgress.idle();
    final isImporting = importProgress.inProgress;

    final backfillStatus = ref.watch(metricsBackfillControllerProvider);
    final missingCountAsync = ref.watch(workoutsMissingMetricsCountProvider);
    final missingCount = missingCountAsync.value ?? 0;

    final importErrorMessage = importAsync.hasError
        ? '${importAsync.error}'
        : null;

    return ESettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Apple Health', style: EText.cardTitle),
          ELayout.vSpace.xs,
          Text(
            '${AppleHealthSyncButton.explanation}\n'
            'A sync also saves any outdoor GPS that isn’t stored yet.',
            style: EText.body.medium.copyWith(color: EColors.textTertiary),
          ),
          ELayout.vSpace.md,
          _importButton(isImporting, ref),
          if (isImporting) ...[
            ELayout.vSpace.sm,
            _importProgressSection(importProgress),
          ] else if (importProgress.status.isNotEmpty) ...[
            ELayout.vSpace.xs,
            Text(
              importProgress.status,
              style: EText.caption.copyWith(color: EColors.success),
            ),
          ],
          if (importErrorMessage != null) ...[
            ELayout.vSpace.sm,
            SelectableText(
              importErrorMessage,
              style: EText.caption.copyWith(color: EColors.danger),
            ),
          ],
          ..._backfillSection(missingCount, backfillStatus, isImporting, ref),
          ELayout.vSpace.sm,
          _pullAllWorkoutsButton(
            isBackfilling: backfillStatus.inProgress,
            isImporting: isImporting,
            ref: ref,
          ),
          ELayout.vSpace.xs,
          Text(
            'Replaces every stored workout since Apr 14, 2026, computes zones again, and saves any outdoor GPS that isn’t stored yet.',
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
          ELayout.vSpace.sm,
          _storeRoutesButton(
            isBackfilling: backfillStatus.inProgress,
            isImporting: isImporting,
            ref: ref,
          ),
          ELayout.vSpace.xs,
          Text(
            'Same GPS save, without pulling workouts again.',
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _importButton(bool isImporting, WidgetRef ref) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: isImporting
          ? null
          : () => ref
                .read(cardioImportControllerProvider.notifier)
                .importRecentWorkouts(),
      child: isImporting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Text(
              'Sync from Apple Health',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
    ),
  );

  Widget _importProgressSection(CardioImportProgress importProgress) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        importProgress.status.isNotEmpty
            ? importProgress.status
            : 'Reading Apple Health…',
        style: EText.caption.copyWith(color: EColors.textTertiary),
      ),
      if (importProgress.totalWorkouts > 0) ...[
        ELayout.vSpace.xs,
        Text(
          '${importProgress.processedWorkouts}/${importProgress.totalWorkouts}',
          style: EText.caption.copyWith(color: EColors.textTertiary),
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
    ],
  );

  Widget _pullAllWorkoutsButton({
    required bool isBackfilling,
    required bool isImporting,
    required WidgetRef ref,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: EColors.surface,
          disabledBackgroundColor: EColors.surface,
          padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
        ),
        onPressed: isBackfilling || isImporting
            ? null
            : () => ref
                  .read(cardioImportControllerProvider.notifier)
                  .importRecentWorkouts(replaceStored: true),
        child: Text(
          'Pull all workouts',
          style: EText.body.medium.copyWith(color: EColors.textPrimary),
        ),
      ),
    );
  }

  Widget _storeRoutesButton({
    required bool isBackfilling,
    required bool isImporting,
    required WidgetRef ref,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: EColors.surface,
          disabledBackgroundColor: EColors.surface,
          padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
        ),
        onPressed: isBackfilling || isImporting
            ? null
            : () => ref
                  .read(cardioImportControllerProvider.notifier)
                  .storeRoutes(),
        child: Text(
          'Store routes',
          style: EText.body.medium.copyWith(color: EColors.textPrimary),
        ),
      ),
    );
  }

  /// Returns the backfill section as a list so the parent can splat it
  /// without leaving a dangling spacer when there's nothing to show.
  List<Widget> _backfillSection(
    int missingCount,
    MetricsBackfillStatus backfillStatus,
    bool isImporting,
    WidgetRef ref,
  ) {
    final hasMissing = missingCount > 0;
    final isBackfilling = backfillStatus.inProgress;
    final hasStatusLabel = backfillStatus.label.isNotEmpty;
    if (!hasMissing && !isBackfilling && !hasStatusLabel) return const [];

    return [
      ELayout.vSpace.md,
      if (hasMissing)
        Text(
          '$missingCount workout${missingCount == 1 ? '' : 's'} missing zone data. '
          'Sync computes these newest first.',
          style: EText.caption.copyWith(color: EColors.warning),
        ),
      if (hasMissing || isBackfilling) ...[
        if (hasMissing) ELayout.vSpace.sm,
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: EColors.surface,
              disabledBackgroundColor: EColors.surface,
              padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
            ),
            onPressed: isBackfilling || isImporting
                ? null
                : () => ref
                      .read(metricsBackfillControllerProvider.notifier)
                      .runBackfill(),
            child: isBackfilling
                ? const CircularProgressIndicator()
                : Text(
                    'Compute missing zones',
                    style: EText.body.medium.copyWith(
                      color: EColors.textPrimary,
                    ),
                  ),
          ),
        ),
      ],
      if (hasStatusLabel) ...[
        ELayout.vSpace.xs,
        Text(
          backfillStatus.label,
          style: EText.caption.copyWith(
            color: backfillStatus.failed
                ? EColors.danger
                : isBackfilling
                ? EColors.textTertiary
                : EColors.success,
          ),
        ),
      ],
    ];
  }
}

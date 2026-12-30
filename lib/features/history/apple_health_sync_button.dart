import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';

/// The Progress header action that runs the full Apple Health sync. Only the
/// iPhone can read Apple Health.
class const AppleHealthSyncButton() extends ConsumerWidget {
  /// What a sync does and what happens without one.
  static const explanation =
      'Sync reads all cardio in Apple Health: it adds new and changed '
      'workouts and removes ones deleted there.\n\n'
      'On its own, opening the app only adds new walks and runs from '
      'yesterday and today, after your first sync.';

  static const _explanationShownFor = Duration(seconds: 10);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final importAsync = ref.watch(cardioImportControllerProvider);
    final bool syncing =
        !importAsync.hasError && (importAsync.value?.inProgress ?? false);
    final bool databaseReady = ref.watch(powerSyncDatabaseProvider).hasValue;
    return Tooltip(
      message: explanation,
      showDuration: _explanationShownFor,
      // Clears the two-line plate; the default offset lands on top of it.
      verticalOffset: ELayout.spaceXl + ELayout.spaceMd,
      margin: const EdgeInsets.symmetric(horizontal: ELayout.spaceLg),
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.surfaceRaised,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
        border: Border.all(color: EColors.border),
      ),
      textStyle: EText.body.medium,
      child: ETintedAction.compact(
        accent: EColors.accentGlow,
        icon: Icons.sync,
        title: syncing ? 'Syncing…' : 'Sync Health',
        subtitle: 'All cardio',
        live: syncing,
        onActivated: syncing || !databaseReady
            ? null
            : () => ref
                  .read(cardioImportControllerProvider.notifier)
                  .importRecentWorkouts(),
      ),
    );
  }
}

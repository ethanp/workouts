import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/cardio/recent_outings.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
import 'package:workouts/services/repositories/server_cardio_workouts.dart';
import 'package:workouts/services/repositories/stored_workout_route.dart';
import 'package:workouts/services/repositories/workout_route_store.dart';
import 'package:ethan_ui/ethan_ui.dart';

import 'cardio_browse_providers.dart';

part 'cardio_import_controller.g.dart';

const _log = ELogger('CardioImportController');

class const CardioImportProgress({
  required final int totalWorkouts,
  required final int processedWorkouts,
  required final bool inProgress,
  final int writtenWorkouts = 0,
  final int skippedUnchanged = 0,
  final int removedWorkouts = 0,
  final int newWorkouts = 0,
  final DateTime? completedAt,
  final String status = '',
}) {
  const new idle()
    : this(totalWorkouts: 0, processedWorkouts: 0, inProgress: false);

  double get progressFraction {
    if (totalWorkouts <= 0) return 0;
    return processedWorkouts / totalWorkouts;
  }
}

@riverpod
class CardioImportController() extends _$CardioImportController {
  @override
  Future<CardioImportProgress> build() async {
    return const CardioImportProgress.idle();
  }

  @override
  set state(AsyncValue<CardioImportProgress> newState) {
    newState.whenOrNull(
      error: (error, stackTrace) =>
          _log.error('CardioImportController error', error, stackTrace),
    );
    super.state = newState;
  }

  static const _idleResetDelay = Duration(seconds: 3);

  Future<void>? _recentOutingsCheck;

  /// Riverpod keeps the last progress as the value of a later error, so a
  /// failed import still carries `inProgress`. It must not block a retry.
  bool get _isImporting => !state.hasError && state.value?.inProgress == true;

  /// Adds walks and runs recorded since yesterday that this phone has not seen
  /// yet. Never deletes and never asks for Health access. The next foreground
  /// tries again, silently when Apple Health is [AppleHealthUnreadable] and
  /// with an error report for any other failure.
  Future<void> addRecentOutings() {
    if (_isImporting) return Future.value();
    return _recentOutingsCheck ??= _addUnseenOutings().whenComplete(
      () => _recentOutingsCheck = null,
    );
  }

  Future<void> _addUnseenOutings() async {
    final database = ref.read(powerSyncDatabaseProvider).value;
    if (database == null) return;
    final pin = ref.keepAlive();
    try {
      final repository = CardioRepositoryPowerSync(database);
      final stored = await repository.storedAppleHealthFingerprints();
      // Nothing imported yet: the first import is the person's to start.
      if (stored.fingerprints.isEmpty) return;
      final seenOutings = await SeenOutingsStore.load();
      final recent = RecentOutings(clock.now(), {
        ...seenOutings.ids,
        for (final workout in stored.fingerprints) workout.normalizedExternalId,
      });
      final listed = <Map<String, dynamic>>[];
      // Write only after the listing ends. A failed write inside the callback
      // would leave Apple Health waiting for an acknowledgement.
      await ref
          .read(healthKitBridgeProvider)
          .importCardioWorkouts(
            maxWorkouts: 20,
            includeRoute: false,
            includeHeartRateSeries: false,
            includeAssociatedSeries: false,
            skipUnchanged: stored.fingerprints,
            onProgress: (_) {},
            onWorkout: (header) async => listed.add(header),
          );
      final additions = listed.where(recent.includes).toList();
      for (final header in additions) {
        await repository.insertImportedWorkout(header);
      }
      await seenOutings.replaceWith(recent.outingIdsIn(listed));
      if (additions.isEmpty) return;
      await ref.read(metricsBackfillControllerProvider.notifier).runBackfill();
    } on AppleHealthUnreadable catch (reason) {
      _log.log('Recent walks and runs not read: ${reason.message}');
    } on ZoneComputeFailed catch (error) {
      // The outings are added, and the backfill status already says this.
      _log.warn('Heart-rate zones for recent outings: $error');
    } catch (error, stackTrace) {
      _log.error('Could not add recent walks and runs', error, stackTrace);
      errorBus.add(AppError('Add recent walks and runs', error, stackTrace));
    } finally {
      pin.close();
    }
  }

  Future<void> importRecentWorkouts({
    int maxWorkouts = 0,
    int maxRoutePoints = 1500,
    bool replaceStored = false,
  }) async {
    final powerSyncDatabase = ref.read(powerSyncDatabaseProvider).value;
    if (powerSyncDatabase == null || _isImporting) return;
    final keepImportAlive = ref.keepAlive();
    try {
      await _requestHealthKitAuthorization();
      final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
      final syncOutcome = await _syncWorkoutsOneByOne(
        cardioRepository,
        maxWorkouts: maxWorkouts,
        maxRoutePoints: maxRoutePoints,
        replaceStored: replaceStored,
      );
      await _computeZonesBeforeComplete();
      final routeOutcome = await _storeMissingRoutes();
      _publishCompletion(
        syncOutcome,
        replaceStored: replaceStored,
        routeOutcome: routeOutcome,
      );
    } catch (error, stackTrace) {
      _reportImportFailure(error, stackTrace);
    } finally {
      keepImportAlive.close();
    }
  }

  Future<void> storeRoutes() async {
    final powerSyncDatabase = ref.read(powerSyncDatabaseProvider).value;
    if (powerSyncDatabase == null || _isImporting) return;
    final keepImportAlive = ref.keepAlive();
    try {
      await _requestHealthKitAuthorization();
      final outcome = await _storeMissingRoutes();
      if (!ref.mounted) return;
      state = AsyncValue.data(
        CardioImportProgress(
          totalWorkouts: outcome.stored + outcome.withoutGps + outcome.failed,
          processedWorkouts:
              outcome.stored + outcome.withoutGps + outcome.failed,
          writtenWorkouts: outcome.stored,
          inProgress: false,
          completedAt: clock.now(),
          status: _routeStoreStatus(outcome),
        ),
      );
      _scheduleResetToIdle();
    } catch (error, stackTrace) {
      _reportImportFailure(error, stackTrace);
    } finally {
      keepImportAlive.close();
    }
  }

  String _routeStoreStatus(RouteStoreOutcome outcome) {
    if (outcome.stored == 0 && outcome.withoutGps == 0 && outcome.failed == 0) {
      return outcome.alreadyStored == 0
          ? 'No outdoor workouts to store routes for.'
          : 'Done. Every outdoor workout already has a stored route.';
    }
    final stored = outcome.stored == 1 ? '1 route' : '${outcome.stored} routes';
    final withoutGps = outcome.withoutGps == 0
        ? null
        : '${outcome.withoutGps} without GPS';
    final failed = outcome.failed == 0 ? null : '${outcome.failed} failed';
    return 'Done. Stored $stored'
        '${withoutGps == null ? '' : ', $withoutGps'}'
        '${failed == null ? '' : ', $failed'}.';
  }

  void _publishProgress({
    required String status,
    int totalWorkouts = 0,
    int processedWorkouts = 0,
    int writtenWorkouts = 0,
    int skippedUnchanged = 0,
  }) {
    if (!ref.mounted) return;
    state = AsyncValue.data(
      CardioImportProgress(
        totalWorkouts: totalWorkouts,
        processedWorkouts: processedWorkouts,
        writtenWorkouts: writtenWorkouts,
        skippedUnchanged: skippedUnchanged,
        inProgress: true,
        status: status,
      ),
    );
  }

  /// Triggers the OS permission prompt (no-op once granted). Routed through
  /// the notifier so any future observer of [healthKitPermissionProvider]
  /// sees the updated status; the notifier self-pins via `ref.keepAlive()`
  /// during the dialog await, so this `ref.read(...).method()` pattern is
  /// safe despite auto-dispose.
  Future<void> _requestHealthKitAuthorization() async {
    _publishProgress(status: 'Requesting Apple Health access…');
    // Apple Health streams one listing at a time.
    await _recentOutingsCheck;
    await ref.read(healthKitPermissionProvider.notifier).requestAuthorization();
  }

  Future<_AppleHealthSyncOutcome> _syncWorkoutsOneByOne(
    CardioRepositoryPowerSync cardioRepository, {
    required int maxWorkouts,
    required int maxRoutePoints,
    required bool replaceStored,
  }) async {
    if (!replaceStored) {
      await _forgetWorkoutsMissingFromServer(cardioRepository);
    }
    _publishProgress(status: 'Asking Apple Health for workouts…');
    final alreadyStored = replaceStored
        ? null
        : await cardioRepository.storedAppleHealthFingerprints();
    var writtenCount = 0;
    var skippedCount = 0;
    final listed = <Map<String, dynamic>>[];
    final listing = await ref
        .read(healthKitBridgeProvider)
        .importCardioWorkouts(
          maxWorkouts: maxWorkouts,
          includeRoute: false,
          includeHeartRateSeries: false,
          includeAssociatedSeries: false,
          maxRoutePoints: maxRoutePoints,
          skipUnchanged: alreadyStored?.fingerprints ?? const [],
          onProgress: (inspectProgress) => _publishProgress(
            status: inspectProgress.caption,
            totalWorkouts: inspectProgress.totalWorkouts,
            processedWorkouts: inspectProgress.completedWorkouts,
            writtenWorkouts: writtenCount,
            skippedUnchanged: skippedCount,
          ),
          onWorkout: (workout) async {
            listed.add(workout);
            if (workout['skippedUnchanged'] == true) {
              skippedCount++;
              return;
            }
            if (await cardioRepository.insertImportedWorkout(workout)) {
              writtenCount++;
            }
          },
        );
    var removedCount = 0;
    if (listing.seenExternalIds.isNotEmpty) {
      removedCount = await cardioRepository
          .deleteAppleHealthWorkoutsMissingFrom(
            listing.seenExternalIds.toSet(),
          );
    }
    await (await SeenOutingsStore.load()).replaceWith(
      RecentOutings(clock.now(), const {}).outingIdsIn(listed),
    );
    return _AppleHealthSyncOutcome(
      listedCount: listing.listedCount,
      writtenCount: writtenCount,
      skippedCount: skippedCount,
      removedCount: removedCount,
    );
  }

  Future<void> _forgetWorkoutsMissingFromServer(
    CardioRepositoryPowerSync cardioRepository,
  ) async {
    _publishProgress(status: 'Checking the server for missing workouts…');
    final Set<String>? serverWorkoutIds = await ServerCardioWorkouts(
      postgrestUrl: ref.read(postgrestUrlProvider),
      postgrestClient: ref.read(postgrestClientProvider),
    ).idsIfReachable();
    if (serverWorkoutIds == null) return;
    final forgotten = await cardioRepository.forgetWorkoutsMissingFromServer(
      serverWorkoutIds,
    );
    if (forgotten == 0) return;
    _log.log('Re-importing $forgotten workouts missing from the server.');
  }

  Future<RouteStoreOutcome> _storeMissingRoutes() {
    final powerSyncDatabase = ref.read(powerSyncDatabaseProvider).value;
    if (powerSyncDatabase == null) {
      return Future.value(
        const RouteStoreOutcome(
          stored: 0,
          alreadyStored: 0,
          withoutGps: 0,
          failed: 0,
        ),
      );
    }
    _publishProgress(status: 'Storing routes…');
    return WorkoutRouteStore(
      powerSync: powerSyncDatabase,
      healthKit: ref.read(healthKitBridgeProvider),
      storedRoute: ref.read(storedWorkoutRouteProvider),
    ).storeMissing(
      onProgress: (done, total) => _publishProgress(
        status: 'Storing routes…',
        totalWorkouts: total,
        processedWorkouts: done,
      ),
    );
  }

  void _publishCompletion(
    _AppleHealthSyncOutcome syncOutcome, {
    required bool replaceStored,
    required RouteStoreOutcome routeOutcome,
  }) {
    if (!ref.mounted) return;
    ref.invalidate(cardioWorkoutsProvider);
    state = AsyncValue.data(
      CardioImportProgress(
        totalWorkouts: syncOutcome.listedCount,
        processedWorkouts: syncOutcome.listedCount,
        writtenWorkouts: syncOutcome.writtenCount,
        skippedUnchanged: syncOutcome.skippedCount,
        removedWorkouts: syncOutcome.removedCount,
        newWorkouts: syncOutcome.writtenCount,
        inProgress: false,
        completedAt: clock.now(),
        status: _completionStatus(
          syncOutcome,
          replaceStored: replaceStored,
          routeOutcome: routeOutcome,
        ),
      ),
    );
    _scheduleResetToIdle();
  }

  String _completionStatus(
    _AppleHealthSyncOutcome syncOutcome, {
    required bool replaceStored,
    required RouteStoreOutcome routeOutcome,
  }) {
    final routes = _storedRoutesSentence(routeOutcome);
    if (syncOutcome.listedCount == 0) {
      return 'No workouts found. Check Apple Health permissions in Settings.$routes';
    }
    if (replaceStored) {
      final written = syncOutcome.writtenCount;
      return 'Done. Replaced $written ${written == 1 ? 'workout' : 'workouts'} from Apple Health.$routes';
    }
    final written = syncOutcome.writtenCount;
    final skipped = syncOutcome.skippedCount;
    final writtenCaption = written == 0
        ? 'no new or changed workouts'
        : '$written new or changed ${written == 1 ? 'workout' : 'workouts'}';
    final skippedCaption = skipped == 0 ? null : '$skipped already present';
    final removedCaption = syncOutcome.removedCount == 0
        ? null
        : 'removed ${syncOutcome.removedCount} no longer in Apple Health';
    return 'Done. Pulled $writtenCaption'
        '${skippedCaption == null ? '' : ', $skippedCaption'}'
        '${removedCaption == null ? '' : ', $removedCaption'}.$routes';
  }

  String _storedRoutesSentence(RouteStoreOutcome outcome) {
    if (outcome.stored == 0 && outcome.failed == 0) return '';
    final stored = outcome.stored == 1 ? '1 route' : '${outcome.stored} routes';
    final failed = outcome.failed == 0 ? '' : ', ${outcome.failed} failed';
    return ' Stored $stored$failed.';
  }

  Future<void> _computeZonesBeforeComplete() async {
    _publishProgress(status: 'Computing heart-rate zones…');
    await ref
        .read(metricsBackfillControllerProvider.notifier)
        .runBackfill(
          onZoneProgress: (done, total) {
            _publishProgress(
              status: 'Computing heart-rate zones…',
              totalWorkouts: total,
              processedWorkouts: done,
            );
          },
        );
  }

  void _scheduleResetToIdle() {
    final completed = state;
    Future.delayed(_idleResetDelay, () {
      if (!ref.mounted || !identical(completed, state)) return;
      state = const AsyncValue.data(CardioImportProgress.idle());
    });
  }

  void _reportImportFailure(Object error, StackTrace stackTrace) {
    _log.error('importRecentWorkouts failed', error, stackTrace);
    errorBus.add(AppError('Apple Health import', error, stackTrace));
    if (!ref.mounted) return;
    state = AsyncValue.error(error, stackTrace);
  }
}

class const _AppleHealthSyncOutcome({
  required final int listedCount,
  required final int writtenCount,
  required final int skippedCount,
  required final int removedCount,
});

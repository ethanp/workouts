import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/features/history/history_provider.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';
import 'package:workouts/services/watch_connectivity_bridge.dart';
import 'package:ethan_ui/ethan_ui.dart';

part 'active_session_provider.g.dart';

const _log = ELogger('ActiveSession');
const _uuid = Uuid();
const _watchBridge = WatchConnectivityBridge();

@riverpod
class ActiveSessionNotifier() extends _$ActiveSessionNotifier {
  @override
  Future<Session?> build() async {
    ref.listen(watchCommandStreamProvider, (_, next) {
      if (state.value == null) return;
      switch (next.value) {
        case 'workoutStopped':
          complete();
        case 'workoutPaused':
          pause();
        case 'workoutResumed':
          resume();
      }
    });
    _followActiveSession();

    // Wait for the DB before querying for a resumable session.
    await ref.watch(powerSyncDatabaseProvider.future);
    if (!ref.mounted) return null;

    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    final StreamSubscription<void> sessionChanges = repository
        .watchForSessionChanges()
        .listen((_) => _pickUpOpenSession());
    ref.onDispose(sessionChanges.cancel);

    try {
      final resumableSession = await repository.fetchResumableSession();
      if (resumableSession != null) {
        _log.log('Restored in-progress session ${resumableSession.id}.');
        _sendWatchCommand(
          () => _watchBridge.startWatchWorkout(sessionId: resumableSession.id),
        );
      }
      return resumableSession;
    } catch (error) {
      _log.log('Failed to restore session: $error');
      return null;
    }
  }

  /// Makes the open session active when none is: one started on another
  /// device, or one that synced here only after launch. The Watch workout is
  /// not started, since nobody asked for the session on this device yet.
  Future<void> _pickUpOpenSession() async {
    if (state.isLoading || state.value != null) return;
    try {
      final Session? openSession = await ref
          .read(sessionRepositoryPowerSyncProvider)
          .fetchOpenSession();
      // One may have been started or resumed here in the meantime.
      if (openSession == null || !ref.mounted || state.value != null) return;
      _log.log('Picked up open session ${openSession.id}.');
      state = AsyncValue.data(openSession);
    } catch (error) {
      _log.log('Failed to look for an open session: $error');
    }
  }

  void _followActiveSession() {
    ProviderSubscription<AsyncValue<Session>>? subscription;
    String? observedSessionId;
    listenSelf((_, next) {
      final String? sessionId = next.value?.id;
      if (observedSessionId == sessionId) return;
      observedSessionId = sessionId;
      subscription?.close();
      if (sessionId == null) return;

      subscription = ref.listen(sessionByIdProvider(sessionId), (_, snapshot) {
        final Session? session = snapshot.value;
        final Session? current = state.value;
        if (session == null || current?.id != sessionId || current == session) {
          return;
        }
        if (session.isComplete) {
          _endActiveSession(sessionId);
          return;
        }
        state = AsyncValue.data(session);
      });
    });
  }

  Future<void> _sendWatchCommand(Future<void> Function() command) async {
    try {
      await command();
    } on PlatformException catch (platformException, stackTrace) {
      if (_isExpectedWatchOfflineException(platformException)) return;
      errorBus.add(
        AppError(
          'Watch',
          platformException,
          stackTrace,
          summary: platformException.message,
        ),
      );
    }
  }

  bool _isExpectedWatchOfflineException(PlatformException platformException) {
    final message = platformException.message?.toLowerCase();
    if (message == null) return false;
    return message.contains('watch is not reachable');
  }

  void _invalidateSessionStreamsIfMounted() {
    if (ref.mounted) {
      ref.invalidate(heartRateTimelineProvider);
      ref.invalidate(sessionHistoryProvider);
    }
  }

  Future<void> start(String templateId) async {
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    final session = await repository.startSession(templateId);
    if (ref.mounted) {
      state = AsyncValue.data(session);
      ref.invalidate(heartRateTimelineProvider);
      ref.read(sessionUIVisibilityProvider.notifier).show();
      _sendWatchCommand(
        () => _watchBridge.startWatchWorkout(sessionId: session.id),
      );
    }
  }

  Future<void> resumeExisting(Session session) async {
    if (state.value?.id != session.id) {
      state = AsyncValue.data(session);
    }
    // Automatically show session UI when resuming
    ref.read(sessionUIVisibilityProvider.notifier).show();
    _sendWatchCommand(
      () => _watchBridge.startWatchWorkout(sessionId: session.id),
    );
  }

  Future<void> logSet({
    required SessionBlock block,
    required WorkoutExercise exercise,
    Weight? weight,
    int? reps,
    Duration? duration,
    int? unitRemaining,
  }) async {
    final activeSession = state.value;
    if (activeSession == null) {
      throw StateError('No active session');
    }
    final nextSetIndex = block.logs
        .where((log) => log.exerciseId == exercise.id)
        .length;
    final sessionSetLog = SessionSetLog(
      id: _uuid.v4(),
      sessionBlockId: block.id,
      exerciseId: exercise.id,
      setIndex: nextSetIndex,
      weight: weight,
      reps: reps,
      duration: duration,
      unitRemaining: unitRemaining,
    );
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.logSet(session: activeSession, setLog: sessionSetLog);
    await _refreshSetProgress(repository, activeSession.id);
  }

  Future<void> unlogSet({
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) async {
    final activeSession = state.value;
    if (activeSession == null) {
      throw StateError('No active session');
    }
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.unlogSet(
      session: activeSession,
      block: block,
      exercise: exercise,
    );
    await _refreshSetProgress(repository, activeSession.id);
  }

  Future<void> _refreshSetProgress(
    SessionRepositoryPowerSync repository,
    String sessionId,
  ) async {
    if (!ref.mounted || state.value?.id != sessionId) return;
    final Session updatedSession = await repository.fetchSessionById(sessionId);
    if (!ref.mounted ||
        state.value?.id != sessionId ||
        updatedSession.isComplete) {
      return;
    }
    state = AsyncValue.data(updatedSession);
  }

  Future<void> complete({String? notes, String? feeling}) async {
    final activeSession = state.value;
    if (activeSession == null) {
      return;
    }
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.completeSession(
      activeSession,
      notes: notes,
      feeling: feeling,
    );
    await _endActiveSession(activeSession.id);
  }

  /// Marks the active session paused in the database, which every device
  /// follows; the Watch follows through `sessionToWatchProvider`. Does nothing
  /// when it is already paused or finished.
  Future<void> pause() async {
    final activeSession = state.value;
    if (activeSession == null ||
        activeSession.isPaused ||
        activeSession.isComplete) {
      return;
    }
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.pauseSession(activeSession);
    state = AsyncValue.data(
      await repository.fetchSessionById(activeSession.id),
    );
  }

  /// Counterpart of [pause].
  Future<void> resume() async {
    final activeSession = state.value;
    if (activeSession == null ||
        !activeSession.isPaused ||
        activeSession.isComplete) {
      return;
    }
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.resumeSession(activeSession);
    state = AsyncValue.data(
      await repository.fetchSessionById(activeSession.id),
    );
  }

  Future<void> discard() async {
    final Session? activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    await repository.discardSession(activeSession.id);
    await _endActiveSession(activeSession.id);
  }

  Future<void> _endActiveSession(String sessionId) async {
    if (!ref.mounted || state.value?.id != sessionId) return;
    final timerStore = ref.read(activeTimerStoreProvider);
    final notifications = ref.read(timerNotificationServiceProvider);
    state = const AsyncValue.data(null);
    _invalidateSessionStreamsIfMounted();
    ref.read(sessionUIVisibilityProvider.notifier).hide();
    _sendWatchCommand(_watchBridge.stopWatchWorkout);
    await Future.wait([timerStore.clear(), notifications.cancel()]);
    if (ref.mounted) await _pickUpOpenSession();
  }

  Future<void> addExercise(SessionBlock block, WorkoutExercise exercise) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.addExercise(activeSession, block.id, exercise),
    );
  }

  Future<void> removeExercise(SessionBlock block, String exerciseId) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.removeExercise(activeSession, block.id, exerciseId),
    );
  }

  Future<void> replaceExercise(
    SessionBlock block,
    String oldExerciseId,
    WorkoutExercise newExercise,
  ) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.replaceExercise(
        activeSession,
        block.id,
        oldExerciseId,
        newExercise,
      ),
    );
  }

  Future<void> addWarmupSet(
    SessionBlock block,
    WorkoutExercise exercise,
  ) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.addWarmupSet(
        session: activeSession,
        block: block,
        exercise: exercise,
      ),
    );
  }

  Future<void> removeWarmupSet(
    SessionBlock block,
    WorkoutExercise exercise,
  ) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.removeWarmupSet(
        session: activeSession,
        block: block,
        exercise: exercise,
      ),
    );
  }

  Future<void> reorderExercises(
    SessionBlock block,
    List<String> orderedExerciseIds,
  ) async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    state = AsyncValue.data(
      await repository.reorderExercises(
        activeSession,
        block.id,
        orderedExerciseIds,
      ),
    );
  }

  Future<void> refreshFromDatabase() async {
    final activeSession = state.value;
    if (activeSession == null) return;
    final repository = ref.read(sessionRepositoryPowerSyncProvider);
    final refreshedSession = await repository.fetchSessionById(
      activeSession.id,
    );
    state = AsyncValue.data(refreshedSession);
  }
}

@riverpod
class SessionUIVisibilityNotifier() extends _$SessionUIVisibilityNotifier {
  @override
  bool build() => false;

  void show() => state = true;

  void hide() => state = false;
}

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/exercise_interval_persistence.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';

/// While listened to, keeps the exercise timer in step with the session: held
/// while the session is paused, and resting after each logged set until it is
/// undone. It follows the session, not the screen, because a set may be logged,
/// or the session paused, from the Watch while this device is locked.
final timerFollowsSessionProvider = Provider.autoDispose<void>((ref) {
  final ActiveTimerStore timerStore = ref.watch(activeTimerStoreProvider);

  ExerciseIntervalPersistence timerOf(Session session, SessionSetLog log) =>
      ExerciseIntervalPersistence(
        store: timerStore,
        notifications: ref.read(timerNotificationServiceProvider),
        identity: TimerIdentity(
          sessionId: session.id,
          blockId: log.sessionBlockId,
          exerciseId: log.exerciseId,
        ),
      );

  void endRestOfUndoneSet(Session session, SessionSetLog undoneLog) {
    final ActiveTimerRecord? timer = timerStore.read();
    if (timer == null || timer.phase != TimerPhase.rest) return;
    final timerOfUndoneSet = timerOf(session, undoneLog);
    if (timerOfUndoneSet.identity.matches(timer)) timerOfUndoneSet.clear();
  }

  void startRestAfter(Session session, SessionSetLog log) {
    final SessionBlock block = session.blocks.firstWhere(
      (block) => block.id == log.sessionBlockId,
    );
    final WorkoutExercise? exercise = block.exercises.firstWhereOrNull(
      (exercise) => exercise.id == log.exerciseId,
    );
    if (exercise == null) return;
    final plan = ExerciseSetPlanContext(block: block, exercise: exercise);
    final setTimer = timerOf(session, log);
    final DateTime now = clock.now();
    // Counted from the set itself: one logged elsewhere can arrive late.
    final DateTime restEndsAt = (log.loggedAt ?? now).toLocal().add(
      plan.restDuration,
    );
    if (!plan.isFullyLogged && restEndsAt.isAfter(now)) {
      setTimer.persistRunning(phase: TimerPhase.rest, endsAt: restEndsAt);
      setTimer.scheduleNotification(
        phase: TimerPhase.rest,
        endsAt: restEndsAt,
        exerciseName: exercise.name,
      );
      return;
    }
    final ActiveTimerRecord? timer = timerStore.read();
    if (timer == null) return;
    // The set is done, so its own countdown is over. So is any that ran out
    // with no card on screen to clear it.
    final bool ranOut = timer.endsAt?.isBefore(now) ?? false;
    if (ranOut || setTimer.identity.matches(timer)) setTimer.clear();
  }

  void holdWhilePaused(Session? session) {
    if (session != null && session.isPaused) {
      unawaited(timerStore.holdForSessionPause(session.pausedAt!));
      unawaited(ref.read(timerNotificationServiceProvider).cancel());
      return;
    }
    final ActiveTimerRecord? released = timerStore.releaseSessionPause();
    if (released == null) return;
    final WorkoutExercise? exercise = session?.id != released.sessionId
        ? null
        : session!.blocks
              .firstWhereOrNull((block) => block.id == released.blockId)
              ?.exercises
              .firstWhereOrNull((each) => each.id == released.exerciseId);
    if (exercise == null) {
      unawaited(timerStore.clear());
      return;
    }
    ExerciseIntervalPersistence(
      store: timerStore,
      notifications: ref.read(timerNotificationServiceProvider),
      identity: TimerIdentity(
        sessionId: released.sessionId,
        blockId: released.blockId,
        exerciseId: released.exerciseId,
      ),
    ).scheduleNotification(
      phase: released.phase,
      endsAt: released.endsAt!,
      exerciseName: exercise.name,
    );
  }

  ref.listen(activeSessionProvider, fireImmediately: true, (previous, next) {
    // Before logged sets, so that the rest of a set logged while paused is held.
    if (next.hasValue) holdWhilePaused(next.value);
    final Session? before = previous?.value;
    final Session? after = next.value;
    if (before == null || after == null || before.id != after.id) return;
    final Map<String, SessionSetLog> logsBefore = _logsById(before);
    final Map<String, SessionSetLog> logsAfter = _logsById(after);

    for (final log in logsBefore.values) {
      if (!logsAfter.containsKey(log.id)) endRestOfUndoneSet(after, log);
    }
    final SessionSetLog? latestNewLog = logsAfter.values
        .where((log) => !logsBefore.containsKey(log.id))
        .sorted(_byLoggedAt)
        .lastOrNull;
    if (latestNewLog != null) startRestAfter(after, latestNewLog);
  });
});

Map<String, SessionSetLog> _logsById(Session session) => {
  for (final block in session.blocks)
    for (final log in block.logs) log.id: log,
};

int _byLoggedAt(SessionSetLog log, SessionSetLog other) {
  final DateTime unstamped = DateTime.fromMillisecondsSinceEpoch(0);
  return (log.loggedAt ?? unstamped).compareTo(other.loggedAt ?? unstamped);
}

import 'dart:async';
import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/block_progress.dart';
import 'package:workouts/features/active_session/current_exercise.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/next_set_drafts.dart';
import 'package:workouts/features/active_session/watch/session_on_watch.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/services/watch_connectivity_bridge.dart';

const _logger = ELogger('SessionToWatch');
const _watchBridge = WatchConnectivityBridge();

/// [SessionOnWatch] for the active session as JSON; null when there is none.
/// Loading until the phone knows whether a session is active, so a relaunch
/// mid-session never clears the Watch.
final sessionOnWatchJsonProvider = Provider.autoDispose<AsyncValue<String?>>((
  ref,
) {
  final AsyncValue<Session?> activeSession = ref.watch(activeSessionProvider);
  if (!activeSession.hasValue) return const AsyncValue.loading();
  final Session? session = activeSession.value;
  if (session == null) return const AsyncValue.data(null);

  final ActiveTimerRecord? activeTimer = ref
      .watch(activeTimerRecordProvider)
      .value;
  BlockProgress progressOf(SessionBlock block) =>
      ref.watch(blockProgressProvider(block));
  final CurrentExercise? currentExercise = CurrentExercise.of(
    session,
    progressOf: progressOf,
    activeTimer: activeTimer,
  );
  return AsyncValue.data(
    jsonEncode(
      SessionOnWatch(
        session: session,
        progressOf: progressOf,
        currentExercise: _withLibraryCues(ref, currentExercise),
        activeTimer: activeTimer,
        nextSetDrafts: ref.watch(nextSetDraftsProvider),
      ).toJson(),
    ),
  );
});

/// The exercise card shows the library's cues once they load; so does the Watch.
CurrentExercise? _withLibraryCues(Ref ref, CurrentExercise? currentExercise) {
  if (currentExercise == null) return null;
  final List<String>? cues = ref
      .watch(exerciseCuesProvider(currentExercise.exercise.id))
      .value;
  if (cues == null) return currentExercise;
  return CurrentExercise(
    block: currentExercise.block,
    exercise: currentExercise.exercise.copyWith(cues: cues),
  );
}

/// While watched, sends each change of the active session to the Watch.
final sessionToWatchProvider = Provider.autoDispose<void>((ref) {
  ref.listen(sessionOnWatchJsonProvider, (_, sessionJson) {
    if (!sessionJson.hasValue) return;
    unawaited(_showOnWatch(sessionJson.value));
  }, fireImmediately: true);
});

Future<void> _showOnWatch(String? sessionJson) async {
  try {
    await _watchBridge.showSessionOnWatch(sessionJson);
  } on PlatformException catch (error) {
    _logger.warn('Could not send the session to the Watch: ${error.message}');
  }
}

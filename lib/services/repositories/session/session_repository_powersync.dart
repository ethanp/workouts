import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';

import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/services/repositories/heart_rate_samples_repository_powersync.dart';
import 'package:workouts/models/exercise_history_entry.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/session_calendar_day.dart';
import 'package:workouts/models/uncounted_stretch.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:workouts/services/powersync/powersync_mappers.dart';
import 'package:workouts/services/repositories/session/exercise_history_store.dart';
import 'package:workouts/services/repositories/session/session_block_swap.dart';
import 'package:workouts/services/repositories/session/session_clock_store.dart';
import 'package:workouts/services/repositories/session/session_exercise_store.dart';
import 'package:workouts/services/repositories/session/session_hydrator.dart';
import 'package:workouts/services/repositories/session/session_materializer.dart';
import 'package:workouts/services/repositories/session/session_set_log_store.dart';
import 'package:workouts/services/repositories/session_metrics_store.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

part 'session_repository_powersync.g.dart';

const _log = ELogger('SessionRepository');

class SessionRepositoryPowerSync(
  final PowerSyncDatabase _powerSync,
  final TemplateRepositoryPowerSync _templateRepository,
) {
  this {
    _sessionHydrator = SessionHydrator(_powerSync);
    _setLogStore = SessionSetLogStore(_powerSync);
    _exerciseStore = SessionExerciseStore(
      _powerSync,
      _sessionHydrator,
      _setLogStore,
    );
    _materializer = SessionMaterializer(_powerSync, _templateRepository);
  }

  late final SessionHydrator _sessionHydrator;
  late final SessionSetLogStore _setLogStore;
  late final SessionExerciseStore _exerciseStore;
  late final SessionMaterializer _materializer;
  late final SessionClockStore _clockStore = SessionClockStore(_powerSync);
  late final SessionMetricsStore _metricsStore = SessionMetricsStore(
    _powerSync,
  );
  late final ExerciseHistoryStore _exerciseHistoryStore = ExerciseHistoryStore(
    _powerSync,
  );

  Future<Session> startSession(String templateId) =>
      _materializer.startSession(templateId);

  Future<void> logSet({
    required Session session,
    required SessionSetLog setLog,
  }) => _setLogStore.logSet(session: session, setLog: setLog);

  Future<void> unlogSet({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) =>
      _setLogStore.unlogSet(session: session, block: block, exercise: exercise);

  Future<Session> fetchSessionById(String sessionId) =>
      _sessionHydrator.fetchSessionById(sessionId);

  Stream<Session> watchSessionById(String sessionId) =>
      _sessionHydrator.watchSessionById(sessionId);

  Future<List<Session>> fetchSessions() => _sessionHydrator.fetchSessions();

  Stream<List<Session>> watchSessions() => _sessionHydrator.watchSessions();

  Stream<List<SessionCalendarDay>> watchSessionCalendarDays() =>
      _sessionHydrator.watchSessionCalendarDays();

  Future<List<Session>> getSessionsForDate(DateTime localDate) =>
      _sessionHydrator.getSessionsForDate(localDate);

  /// Ends the session as of [LeftOpenSessions.endWhenFinishedAt].
  Future<void> completeSession(
    Session session, {
    String? notes,
    String? feeling,
  }) async {
    final completedAt = await LeftOpenSessions(_powerSync)
        .endWhenFinishedAt(clock.now(), sessionId: session.id);
    await _writeCompletion(
      _powerSync,
      sessionId: session.id,
      completedAt: completedAt,
      activeDuration: _activeDuration(
        startedAt: session.startedAt,
        endedAt: completedAt,
        pausedAt: session.pausedAt,
        totalPaused: session.totalPausedDuration,
        uncountedStretches: session.uncountedStretches,
      ),
      notes: notes ?? '',
    );
    await _metricsStore.computeAndStore(session.id);
  }

  /// [endedAt] less the finished pauses and the one still running then.
  static Duration _activeDuration({
    required DateTime startedAt,
    required DateTime endedAt,
    required DateTime? pausedAt,
    required Duration totalPaused,
    required List<UncountedStretch> uncountedStretches,
  }) {
    var activeDuration = endedAt.difference(startedAt);
    var pausedWithin = totalPaused;
    for (final stretch in uncountedStretches) {
      pausedWithin -= stretch.after(endedAt);
    }
    // Pauses longer than the session itself came after [endedAt].
    if (pausedWithin <= activeDuration) activeDuration -= pausedWithin;
    if (pausedAt != null && pausedAt.isBefore(endedAt)) {
      activeDuration -= endedAt.difference(pausedAt);
    }
    return activeDuration.isNegative ? Duration.zero : activeDuration;
  }

  /// Null [notes] keeps what the session already has.
  static Future<void> _writeCompletion(
    SqliteConnection powerSync, {
    required String sessionId,
    required DateTime completedAt,
    required Duration activeDuration,
    String? notes,
  }) async {
    final String completedAtText = completedAt.toUtc().toIso8601String();
    // A pause still running becomes a stretch, so its heart rate stays out.
    await powerSync.execute(
      '''
      UPDATE sessions
      SET uncounted_stretches = json_insert(
            COALESCE(uncounted_stretches, '[]'), '\$[#]',
            json_object(
              'from', paused_at, 'to', ?, 'removesHeartRate', json('false')
            )
          ),
          total_paused_duration_seconds =
            COALESCE(total_paused_duration_seconds, 0) + CAST(ROUND(
              (julianday(?) - julianday(paused_at)) * 86400
            ) AS INTEGER)
      WHERE id = ? AND julianday(paused_at) < julianday(?)
      ''',
      [completedAtText, completedAtText, sessionId, completedAtText],
    );
    await powerSync.execute(
      '''
      UPDATE sessions
      SET completed_at = ?, duration_seconds = ?, notes = COALESCE(?, notes),
          paused_at = NULL, updated_at = ?
      WHERE id = ?
      ''',
      [
        completedAtText,
        activeDuration.inSeconds,
        notes,
        clock.now().toUtc().toIso8601String(),
        sessionId,
      ],
    );
    final readings = await HeartRateSamplesRepository(powerSync)
        .fetchCountedReadings(sessionId);
    if (readings.isEmpty) return;
    final bpms = readings.mapL((reading) => reading.bpm);
    await powerSync.execute(
      'UPDATE sessions SET average_heart_rate = ?, max_heart_rate = ? '
      'WHERE id = ?',
      [bpms.average.round(), bpms.max, sessionId],
    );
  }

  Future<void> discardSession(String sessionId) async {
    await _powerSync.execute('DELETE FROM sessions WHERE id = ?', [sessionId]);
    _log.log('Deleted session $sessionId (queued for upload).');
  }

  /// The session to pick back up, if any. Settles the ones left open too long
  /// on the way; see [LeftOpenSessions.settle].
  Future<Session?> fetchResumableSession() async {
    final SettledSessions settled = await LeftOpenSessions(_powerSync).settle(
      now: clock.now(),
      lastSyncedAt: _powerSync.currentStatus.lastSyncedAt,
    );
    for (final finishedId in settled.finishedIds) {
      await _metricsStore.computeAndStore(finishedId);
    }
    final String? resumableId = settled.resumableId;
    if (resumableId == null) return null;
    _log.log('Resuming in-progress session $resumableId.');
    return _sessionHydrator.fetchSessionById(resumableId);
  }

  /// The session [fetchResumableSession] would offer, changing nothing.
  Future<Session?> fetchOpenSession() async {
    final String? openId = await LeftOpenSessions(_powerSync)
        .resumableId(now: clock.now());
    return openId == null ? null : _sessionHydrator.fetchSessionById(openId);
  }

  /// Emits once when listened to, then each time any session is started,
  /// changed, finished or discarded, on this device or synced from another.
  Stream<void> watchForSessionChanges() => _powerSync.watch(
    'SELECT id FROM sessions WHERE completed_at IS NULL',
    triggerOnTables: const {'sessions'},
  );

  Future<List<Session>> history() async {
    final sessions = await fetchSessions();

    sessions.sort((sessionA, sessionB) {
      if (sessionA.isInProgress && sessionB.isComplete) return -1;
      if (sessionA.isComplete && sessionB.isInProgress) return 1;
      if (sessionA.isInProgress && sessionB.isInProgress) {
        return sessionB.startedAt.compareTo(sessionA.startedAt);
      }
      return sessionB.completedAt!.compareTo(sessionA.completedAt!);
    });

    return sessions;
  }

  Future<void> pauseSession(Session session) async {
    final now = clock.now().toUtc().toIso8601String();
    await _powerSync.execute(
      'UPDATE sessions SET paused_at = ?, updated_at = ? WHERE id = ?',
      [now, now, session.id],
    );
  }

  Future<void> updateSessionDuration(
    String sessionId,
    Duration duration,
  ) async {
    final now = clock.now().toUtc().toIso8601String();
    await _powerSync.execute(
      'UPDATE sessions SET duration_seconds = ?, updated_at = ? WHERE id = ?',
      [duration.inSeconds, now, sessionId],
    );
  }

  Future<void> resumeSession(Session session) => _clockStore.resume(session);

  Future<void> cutFromClock(Session session, {required DateTime since}) =>
      _clockStore.cut(session, since: since);

  Future<Session> addExercise(
    Session session,
    String blockId,
    WorkoutExercise exercise,
  ) => _exerciseStore.addExercise(session, blockId, exercise);

  Future<Session> removeExercise(
    Session session,
    String blockId,
    String exerciseId,
  ) => _exerciseStore.removeExercise(session, blockId, exerciseId);

  Future<Session> replaceExercise(
    Session session,
    String blockId,
    String oldExerciseId,
    WorkoutExercise newExercise,
  ) => _exerciseStore.replaceExercise(
    session,
    blockId,
    oldExerciseId,
    newExercise,
  );

  /// See [SessionBlockSwap.replace].
  Future<Session> replaceBlock(
    Session session,
    String blockId,
    WorkoutBlock plan,
  ) async {
    await SessionBlockSwap(_powerSync)
        .replace(session: session, blockId: blockId, plan: plan);
    return _sessionHydrator.fetchSessionById(session.id);
  }

  Future<Session> reorderExercises(
    Session session,
    String blockId,
    List<String> orderedExerciseIds,
  ) => _exerciseStore.reorderExercises(session, blockId, orderedExerciseIds);

  Future<Session> addWarmupSet({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) => _persistMutatedWarmupSets(
    session: session,
    block: block,
    exercise: exercise,
    mutate: (warmupSets) => warmupSets.withOneAdded(),
  );

  Future<Session> removeWarmupSet({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) => _persistMutatedWarmupSets(
    session: session,
    block: block,
    exercise: exercise,
    mutate: (warmupSets) => warmupSets.withOneRemoved(),
  );

  Future<Session> _persistMutatedWarmupSets({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
    required List<PlannedSet> Function(WarmupSets) mutate,
  }) async {
    final loggedSetCount = block.logs
        .where((log) => log.exerciseId == exercise.id)
        .length;
    final warmupSets = WarmupSets(
      plannedSets: exercise.plannedSets,
      exercise: exercise,
      loggedSetCount: loggedSetCount,
    );
    await _exerciseStore.updatePlannedSets(
      sessionId: session.id,
      sessionBlockId: block.id,
      exerciseId: exercise.id,
      plannedSets: mutate(warmupSets),
    );
    return _sessionHydrator.fetchSessionById(session.id);
  }

  Future<List<ExerciseHistoryEntry>> fetchExerciseHistory({
    required String exerciseId,
    int limit = 10,
  }) => _exerciseHistoryStore.fetch(exerciseId: exerciseId, limit: limit);

  Future<void> recomputeZones({
    void Function(int done, int total)? onProgress,
  }) => _metricsStore.recomputeAllZones(onProgress: onProgress);

  Future<void> backfillMissingMetrics() => _metricsStore.backfillMissing();
}

/// Sessions never finished, on this device or another one that syncs here.
/// A logged set is recorded work, so a session holding one is never deleted.
class LeftOpenSessions(final SqliteConnection _powerSync) {
  /// A session changed within this long may still be running somewhere.
  static const resumableWindow = Duration(hours: 12);

  /// Finished within this long of its last set, a session was still going: a
  /// stretch, or a block whose sets are not logged.
  static const longestUnloggedEnding = Duration(hours: 1);

  /// When a session really ended if Finish is tapped at [finishedAt]: then, or
  /// at its last logged set when that is more than [longestUnloggedEnding]
  /// earlier, because the hours since were not training.
  Future<DateTime> endWhenFinishedAt(
    DateTime finishedAt, {
    required String sessionId,
  }) async {
    final lastTimedSet = await _powerSync.getOptional(
      '''
      SELECT session_set_logs.logged_at FROM session_blocks
      JOIN session_set_logs ON session_set_logs.block_id = session_blocks.id
      WHERE session_blocks.session_id = ?
        AND session_set_logs.logged_at IS NOT NULL
      ORDER BY julianday(session_set_logs.logged_at) DESC
      LIMIT 1
      ''',
      [sessionId],
    );
    if (lastTimedSet == null) return finishedAt;
    final lastSetAt = DateTime.parse(lastTimedSet['logged_at']! as String);
    return finishedAt.difference(lastSetAt) > longestUnloggedEnding
        ? lastSetAt
        : finishedAt;
  }

  /// The latest-started session still inside [resumableWindow], if any.
  Future<String?> resumableId({required DateTime now}) async {
    final openRows = await _powerSync.getAll('''
      SELECT id, started_at, updated_at FROM sessions
      WHERE completed_at IS NULL
      ORDER BY julianday(started_at) DESC
      ''');
    for (final openRow in openRows) {
      if (!now.isAfter(_lastChangedAt(openRow).add(resumableWindow))) {
        return openRow['id']! as String;
      }
    }
    return null;
  }

  static DateTime _lastChangedAt(Map<String, Object?> sessionRow) =>
      DateTime.parse(
        (sessionRow['updated_at'] ?? sessionRow['started_at'])! as String,
      );

  /// Inside [resumableWindow], offers the latest-started session and leaves any
  /// others alone. Past it, a session with a logged set is completed as of its
  /// latest set (its last change, for sets that carry no time). One without is deleted, but only if this device has synced
  /// since the window closed: until then, sets logged on another device may
  /// not have arrived, and deleting the session would take them with it.
  Future<SettledSessions> settle({
    required DateTime now,
    required DateTime? lastSyncedAt,
  }) async {
    final openRows = await _powerSync.getAll('''
      SELECT id, started_at, updated_at, paused_at,
             total_paused_duration_seconds, uncounted_stretches,
             EXISTS (
               SELECT 1 FROM session_blocks
               JOIN session_set_logs
                 ON session_set_logs.block_id = session_blocks.id
               WHERE session_blocks.session_id = sessions.id
             ) AS has_logged_set,
             (
               SELECT session_set_logs.logged_at FROM session_blocks
               JOIN session_set_logs
                 ON session_set_logs.block_id = session_blocks.id
               WHERE session_blocks.session_id = sessions.id
               ORDER BY julianday(session_set_logs.logged_at) DESC
               LIMIT 1
             ) AS last_set_logged_at
      FROM sessions
      WHERE completed_at IS NULL
      ORDER BY julianday(started_at) DESC
      ''');

    final String? resumableId = await this.resumableId(now: now);
    final finishedIds = <String>[];
    for (final openRow in openRows) {
      final sessionId = openRow['id']! as String;
      final startedAt = DateTime.parse(openRow['started_at']! as String);
      final DateTime lastChangedAt = _lastChangedAt(openRow);
      final DateTime windowClosedAt = lastChangedAt.add(resumableWindow);

      if (!now.isAfter(windowClosedAt)) continue;
      if (openRow['has_logged_set'] == 1) {
        final pausedAtText = openRow['paused_at'] as String?;
        final loggedAtText = openRow['last_set_logged_at'] as String?;
        final DateTime endedAt = loggedAtText == null
            ? lastChangedAt
            : DateTime.parse(loggedAtText);
        await SessionRepositoryPowerSync._writeCompletion(
          _powerSync,
          sessionId: sessionId,
          completedAt: endedAt,
          activeDuration: SessionRepositoryPowerSync._activeDuration(
            startedAt: startedAt,
            endedAt: endedAt,
            pausedAt: pausedAtText == null
                ? null
                : DateTime.parse(pausedAtText),
            totalPaused: Duration(
              seconds: openRow['total_paused_duration_seconds'] as int? ?? 0,
            ),
            uncountedStretches: uncountedStretchesFromColumn(
              openRow['uncounted_stretches'],
            ),
          ),
        );
        finishedIds.add(sessionId);
        _log.log('Completed left-open session $sessionId.');
      } else if (lastSyncedAt?.isAfter(windowClosedAt) ?? false) {
        await _powerSync.execute('DELETE FROM sessions WHERE id = ?', [
          sessionId,
        ]);
        _log.log('Discarded left-open session $sessionId with no logged set.');
      }
    }
    return SettledSessions(resumableId: resumableId, finishedIds: finishedIds);
  }
}

class const SettledSessions({
  required final String? resumableId,
  required final List<String> finishedIds,
});

@riverpod
SessionRepositoryPowerSync sessionRepositoryPowerSync(Ref ref) {
  final powerSync = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSync == null) {
    throw StateError('PowerSync database not initialized');
  }
  final templateRepository = ref.watch(templateRepositoryPowerSyncProvider);
  return SessionRepositoryPowerSync(powerSync, templateRepository);
}

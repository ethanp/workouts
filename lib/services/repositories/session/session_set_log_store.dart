import 'package:clock/clock.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';

class SessionSetLogStore(final SqliteConnection _powerSync) {
  Future<void> logSet({
    required Session session,
    required SessionSetLog setLog,
  }) async {
    final now = clock.now().toUtc().toIso8601String();

    await _powerSync.execute(
      '''
      INSERT INTO session_set_logs (
        id, block_id, exercise_id, set_index,
        weight_kg, reps, duration_seconds, unit_remaining, logged_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        setLog.id,
        setLog.sessionBlockId,
        setLog.exerciseId,
        setLog.setIndex,
        setLog.weight?.kilograms,
        setLog.reps,
        setLog.duration?.inSeconds,
        setLog.unitRemaining,
        setLog.loggedAt?.toUtc().toIso8601String() ?? now,
      ],
    );

    await touchSessionUpdatedAt(session.id, now);
  }

  Future<void> unlogSet({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) async {
    final latestLogRows = await _powerSync.getAll(
      '''
      SELECT set_index FROM session_set_logs
      WHERE block_id = ? AND exercise_id = ?
      ORDER BY set_index DESC
      LIMIT 1
      ''',
      [block.id, exercise.id],
    );

    if (latestLogRows.isEmpty) return;

    final latestSetIndex = latestLogRows.first['set_index'] as int;

    await _powerSync.execute(
      '''
      DELETE FROM session_set_logs
      WHERE block_id = ? AND exercise_id = ? AND set_index = ?
      ''',
      [block.id, exercise.id, latestSetIndex],
    );

    await touchSessionUpdatedAt(
      session.id,
      clock.now().toUtc().toIso8601String(),
    );
  }

  Future<void> touchSessionUpdatedAt(String sessionId, String now) =>
      _powerSync.execute('UPDATE sessions SET updated_at = ? WHERE id = ?', [
        now,
        sessionId,
      ]);
}

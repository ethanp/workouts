import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/uncounted_stretch.dart';

/// Writes the time a session's clock leaves out.
class SessionClockStore(final SqliteConnection _powerSync) {
  /// Ends [session]'s running pause. Does nothing when it is not paused.
  Future<void> resume(Session session) async {
    final DateTime? pausedAt = session.pausedAt;
    if (pausedAt == null) return;

    final now = clock.now();
    await _write(
      _powerSync,
      session.copyWith(
        pausedAt: null,
        totalPausedDuration:
            session.totalPausedDuration + now.difference(pausedAt),
        uncountedStretches: [
          ...session.uncountedStretches,
          UncountedStretch(from: pausedAt, to: now, removesHeartRate: false),
        ],
      ),
    );
  }

  /// Cuts the session clock back to what it showed at [since] and deletes the
  /// heart rate recorded from then on. Logged sets stay. Readings from that
  /// time that arrive later are refused by
  /// `HeartRateSamplesRepository.addSample`.
  Future<void> cut(Session session, {required DateTime since}) async {
    final Session cutSession = session.withClockCutSince(
      since,
      now: clock.now(),
    );
    await _powerSync.writeTransaction((transaction) async {
      await _write(transaction, cutSession);
      await transaction.execute(
        'DELETE FROM heart_rate_samples '
        'WHERE session_id = ? AND julianday(timestamp) >= julianday(?)',
        [
          session.id,
          cutSession.uncountedStretches.last.from.toUtc().toIso8601String(),
        ],
      );
    });
  }

  static Future<void> _write(SqliteWriteContext powerSync, Session session) =>
      powerSync.execute(
        '''
    UPDATE sessions
    SET paused_at = ?, total_paused_duration_seconds = ?,
        uncounted_stretches = ?, updated_at = ?
    WHERE id = ?
    ''',
        [
          session.pausedAt?.toUtc().toIso8601String(),
          session.totalPausedDuration.inSeconds,
          jsonEncode(session.uncountedStretches),
          clock.now().toUtc().toIso8601String(),
          session.id,
        ],
      );
}

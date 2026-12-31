import 'package:clock/clock.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session_clock.dart';
import 'package:workouts/models/timestamped_heart_rate.dart';
import 'package:workouts/services/powersync/powersync_mappers.dart';
import 'package:ethan_sync/ethan_sync.dart';

part 'heart_rate_samples_repository_powersync.g.dart';

@riverpod
HeartRateSamplesRepository heartRateSamplesRepositoryPowerSync(Ref ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return HeartRateSamplesRepository(powerSyncDatabase);
}

class HeartRateSamplesRepository(final SqliteConnection _powerSync) {
  Stream<List<HeartRateSample>> watchSamplesForSession(String sessionId) {
    return _powerSync
        .watch(
          '''
          SELECT * FROM heart_rate_samples
          WHERE session_id = ?
          ORDER BY julianday(timestamp) ASC
          ''',
          parameters: [sessionId],
        )
        .map((sampleRows) => sampleRows.mapL(HeartRateSample.fromRow));
  }

  /// The readings taken while the session's clock was counting, oldest first.
  /// None for a session that does not exist.
  Future<List<TimestampedHeartRate>> fetchCountedReadings(
    String sessionId,
  ) async {
    final sessionRows = await _powerSync.getAll(
      '''
      SELECT started_at, paused_at, completed_at, uncounted_stretches
      FROM sessions WHERE id = ?
      ''',
      [sessionId],
    );
    if (sessionRows.isEmpty) return const [];
    final String? stoppedAt =
        (sessionRows.first['completed_at'] ?? sessionRows.first['paused_at'])
            as String?;
    final clock = SessionClock(
      startedAt: DateTime.parse(sessionRows.first['started_at'] as String),
      stoppedAt: stoppedAt == null ? null : DateTime.parse(stoppedAt),
      uncountedStretches: uncountedStretchesFromColumn(
        sessionRows.first['uncounted_stretches'],
      ),
    );
    final sampleRows = await _powerSync.getAll(
      '''
      SELECT timestamp, bpm FROM heart_rate_samples
      WHERE session_id = ?
      ORDER BY julianday(timestamp) ASC
      ''',
      [sessionId],
    );
    return sampleRows
        .map(
          (sampleRow) => TimestampedHeartRate(
            timestamp: DateTime.parse(sampleRow['timestamp'] as String),
            bpm: sampleRow['bpm'] as int,
          ),
        )
        .where((reading) => clock.counts(reading.timestamp))
        .toList();
  }

  /// Keeps nothing from time cut out of the session: the Watch sends readings
  /// buffered while out of reach after the cut.
  Future<void> addSample(HeartRateSample sample) async {
    await _powerSync.execute(
      r'''
      INSERT OR IGNORE INTO heart_rate_samples (
        id, session_id, timestamp, bpm, source, energy_kcal, created_at, updated_at
      )
      SELECT ?, ?, ?, ?, ?, ?, ?, ?
      WHERE NOT EXISTS (
        SELECT 1 FROM sessions, json_each(sessions.uncounted_stretches) AS cut
        WHERE sessions.id = ?
          AND json_extract(cut.value, '$.removesHeartRate')
          AND julianday(?) BETWEEN
              julianday(json_extract(cut.value, '$.from'))
              AND julianday(json_extract(cut.value, '$.to'))
      )
      ''',
      [
        sample.id,
        sample.sessionId,
        sample.timestamp.toIso8601String(),
        sample.bpm,
        sample.source,
        sample.energyKcal,
        clock.now().toIso8601String(),
        clock.now().toIso8601String(),
        sample.sessionId,
        sample.timestamp.toIso8601String(),
      ],
    );
  }
}

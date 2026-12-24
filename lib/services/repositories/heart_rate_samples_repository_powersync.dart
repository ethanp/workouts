import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/heart_rate_sample.dart';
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

  Future<List<HeartRateSample>> fetchSamplesForSession(String sessionId) async {
    final sampleRows = await _powerSync.getAll(
      '''
      SELECT * FROM heart_rate_samples
      WHERE session_id = ?
      ORDER BY timestamp ASC
      ''',
      [sessionId],
    );
    return sampleRows.mapL(HeartRateSample.fromRow);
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
        DateTime.now().toIso8601String(),
        DateTime.now().toIso8601String(),
        sample.sessionId,
        sample.timestamp.toIso8601String(),
      ],
    );
  }
}

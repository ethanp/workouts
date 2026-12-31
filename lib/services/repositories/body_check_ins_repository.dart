import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/body_check_in.dart';

part 'body_check_ins_repository.g.dart';

class BodyCheckInsRepository(final SqliteConnection _powerSync) {
  // Local rows store times with a `T`, rows from the server with a space, so
  // they are ordered as times rather than as text.
  static const _newestFirst =
      'SELECT * FROM body_check_ins ORDER BY julianday(recorded_at) DESC';

  Stream<List<BodyCheckIn>> watchAll() => _powerSync
      .watch(_newestFirst)
      .map((checkInRows) => checkInRows.mapL(BodyCheckIn.fromRow));

  /// Null until the first check-in.
  Stream<BodyCheckIn?> watchLatest() => _powerSync
      .watch('$_newestFirst LIMIT 1')
      .map(
        (checkInRows) =>
            checkInRows.isEmpty ? null : BodyCheckIn.fromRow(checkInRows.first),
      );

  /// Upserts by id.
  Future<void> save(BodyCheckIn checkIn) {
    final Map<String, Object?> row = checkIn.toRow();
    return _powerSync.upsert('body_check_ins', {
      ...row,
      'created_at': row['recorded_at'],
      'updated_at': clock.now().toUtc().toIso8601String(),
    });
  }
}

@riverpod
BodyCheckInsRepository bodyCheckInsRepository(Ref ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return BodyCheckInsRepository(powerSyncDatabase);
}

/// Newest first.
@riverpod
Stream<List<BodyCheckIn>> bodyCheckIns(Ref ref) =>
    ref.watch(bodyCheckInsRepositoryProvider).watchAll();

@riverpod
Stream<BodyCheckIn?> latestBodyCheckIn(Ref ref) =>
    ref.watch(bodyCheckInsRepositoryProvider).watchLatest();

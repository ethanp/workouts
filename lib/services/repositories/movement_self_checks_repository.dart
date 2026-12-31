import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/movement_self_check.dart';

part 'movement_self_checks_repository.g.dart';

class MovementSelfChecksRepository(final SqliteConnection _powerSync) {
  /// Newest first.
  Stream<List<MovementSelfCheck>> watchAll() => _powerSync
      .watch(
        'SELECT * FROM movement_self_checks '
        'ORDER BY julianday(recorded_at) DESC',
      )
      .map((selfCheckRows) => selfCheckRows.mapL(MovementSelfCheck.fromRow));

  /// Upserts by id.
  Future<void> save(MovementSelfCheck selfCheck) {
    final Map<String, Object?> row = selfCheck.toRow();
    return _powerSync.upsert('movement_self_checks', {
      ...row,
      'created_at': row['recorded_at'],
      'updated_at': clock.now().toUtc().toIso8601String(),
    });
  }
}

@riverpod
MovementSelfChecksRepository movementSelfChecksRepository(Ref ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return MovementSelfChecksRepository(powerSyncDatabase);
}

/// Newest first.
@riverpod
Stream<List<MovementSelfCheck>> movementSelfChecks(Ref ref) =>
    ref.watch(movementSelfChecksRepositoryProvider).watchAll();

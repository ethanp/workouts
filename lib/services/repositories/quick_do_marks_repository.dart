import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/quick_do_mark.dart';

class QuickDoMarksRepository(final SqliteConnection _powerSync) {
  Stream<List<QuickDoMark>> watchAll() => _powerSync
      .watch('SELECT * FROM quick_do_marks ORDER BY id')
      .map(
        (markRows) => [
          for (final markRow in markRows) ?QuickDoMark.tryFromRow(markRow),
        ],
      );

  /// Upserts by id, so a slot is done once.
  Future<void> save(QuickDoMark mark) {
    final String savedAt = clock.now().toUtc().toIso8601String();
    return _powerSync.upsert('quick_do_marks', {
      ...mark.toRow(),
      'created_at': savedAt,
      'updated_at': savedAt,
    });
  }

  Future<void> delete(String id) =>
      _powerSync.execute('DELETE FROM quick_do_marks WHERE id = ?', [id]);
}

final quickDoMarksRepositoryProvider = Provider<QuickDoMarksRepository>((ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return QuickDoMarksRepository(powerSyncDatabase);
});

final quickDoMarksProvider = StreamProvider<List<QuickDoMark>>(
  (ref) => ref.watch(quickDoMarksRepositoryProvider).watchAll(),
);

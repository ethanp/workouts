import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/freedom_observation.dart';

final freedomRepositoryProvider = Provider.autoDispose<FreedomRepository>(
  (ref) => FreedomRepository(ref.watch(powerSyncDatabaseProvider).requireValue),
);

final freedomObservationsProvider =
    StreamProvider.autoDispose<List<FreedomObservation>>(
      (ref) => ref.watch(freedomRepositoryProvider).watchAll(),
    );

class FreedomRepository(final SqliteConnection _database) {
  Stream<List<FreedomObservation>> watchAll() => _database
      .watch('SELECT * FROM freedom_observations ORDER BY day')
      .map((rows) => rows.map(FreedomObservation.fromRow).toList());

  Future<void> save(FreedomObservation observation) =>
      _database.upsert('freedom_observations', {
        'id': observation.id,
        'measure': observation.measure.name,
        'day': observation.day,
        'phase': observation.phase.name,
        'reading': observation.reading,
        'updated_at': clock.now().toUtc().toIso8601String(),
      });
}

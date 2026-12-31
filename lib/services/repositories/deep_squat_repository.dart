import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/deep_squat_path.dart';

final deepSquatRepositoryProvider = Provider.autoDispose<DeepSquatRepository>(
  (ref) =>
      DeepSquatRepository(ref.watch(powerSyncDatabaseProvider).requireValue),
);

final deepSquatPathProvider = StreamProvider.autoDispose<DeepSquatPath>(
  (ref) => ref.watch(deepSquatRepositoryProvider).watchPath(),
);

class DeepSquatRepository(final SqliteConnection _database) {
  static const _uuid = Uuid();

  /// One query over both tables, so a change to either re-reads the whole path.
  /// A mark has no `seconds`. Rows of a step this build does not know are left
  /// out.
  Stream<DeepSquatPath> watchPath() => _database
      .watch(
        'SELECT id, step, held_at AS recorded_at, seconds '
        'FROM deep_squat_holds '
        'UNION ALL '
        'SELECT id, id, easy_since, NULL FROM deep_squat_easy_steps',
      )
      .map((pathRows) {
        final easySince = <DeepSquatStep, DateTime>{};
        final holds = <DeepSquatHold>[];
        for (final pathRow in pathRows) {
          final step = DeepSquatStep.values.asNameMap()[pathRow['step']];
          if (step == null) continue;
          final recordedAt = DateTime.parse(pathRow['recorded_at'] as String)
              .toLocal();
          final seconds = pathRow['seconds'] as int?;
          if (seconds == null) {
            easySince[step] = recordedAt;
          } else {
            holds.add(
              DeepSquatHold(
                id: pathRow['id'] as String,
                step: step,
                heldAt: recordedAt,
                duration: Duration(seconds: seconds),
              ),
            );
          }
        }
        return DeepSquatPath(easySince: easySince, holds: holds);
      });

  /// A step's mark has the step's name as its id, so marking twice keeps one.
  Future<void> markEasy(DeepSquatStep step) => _database.upsert(
    'deep_squat_easy_steps',
    {'id': step.name, 'easy_since': clock.now().toUtc().toIso8601String()},
  );

  Future<void> unmarkEasy(DeepSquatStep step) => _database.execute(
    'DELETE FROM deep_squat_easy_steps WHERE id = ?',
    [step.name],
  );

  Future<void> saveHold(DeepSquatStep step, Duration duration) =>
      _database.upsert('deep_squat_holds', {
        'id': _uuid.v4(),
        'step': step.name,
        'held_at': clock.now().toUtc().toIso8601String(),
        'seconds': duration.inSeconds,
      });
}

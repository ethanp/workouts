import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';

import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/movement_self_checks_repository.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('body_records_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  test(
    'a correction survives reopening without replacing the baseline',
    () async {
      final store = FreedomRepository(database);
      for (final value in ['Free', 'Restricted', 'Some tension']) {
        await store.save(
          FreedomObservation(
            day: '2026-06-17',
            measure: FreedomMeasure.opening,
            phase: value == 'Free' ? FreedomPhase.before : FreedomPhase.after,
            reading: value,
          ),
        );
      }
      final rows = await FreedomRepository(database).watchAll().first;
      expect(rows, hasLength(2));
      expect(
        rows.singleWhere((row) => row.phase == FreedomPhase.before).reading,
        'Free',
      );
      expect(
        rows.singleWhere((row) => row.phase == FreedomPhase.after).reading,
        'Some tension',
      );
    },
  );

  test('saving a self-check again replaces it', () async {
    final repository = MovementSelfChecksRepository(database);
    MovementSelfCheck selfCheck(int seconds) => MovementSelfCheck(
      id: 'check',
      recordedAt: DateTime.utc(2026, 3, 1),
      leftLegBalanceSeconds: seconds,
      rightLegBalanceSeconds: 20,
      deepSquat: MovementQuality.almost,
      leftShoulderRotation: MovementQuality.easy,
      rightShoulderRotation: MovementQuality.limited,
    );

    await repository.save(selfCheck(10));
    await repository.save(selfCheck(15));

    final stored = await repository.watchAll().first;
    expect(stored.single.leftLegBalanceSeconds, 15);
  });
}

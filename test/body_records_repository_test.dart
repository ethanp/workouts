import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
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
    'check-ins come back newest first, whichever way the time was stored',
    () async {
      final repository = BodyCheckInsRepository(database);
      expect(await repository.watchLatest().first, isNull);

      await repository.save(
        BodyCheckIn(
          id: 'morning',
          recordedAt: DateTime.utc(2026, 3, 1, 8),
          complaints: const [],
        ),
      );
      // The server's text form of a later time.
      await database.execute(
        'INSERT INTO body_check_ins (id, recorded_at, complaints) VALUES '
        "('evening', '2026-03-01 20:00:00.000Z', "
        '\'[{"area":"neck","severity":"mild"}]\')',
      );

      final checkIns = await repository.watchAll().first;
      expect(checkIns.map((checkIn) => checkIn.id), ['evening', 'morning']);
      final latest = (await repository.watchLatest().first)!;
      expect(latest.id, 'evening');
      expect(latest.complaints.single, isA<NeckComplaint>());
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

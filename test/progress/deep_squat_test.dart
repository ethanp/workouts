import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/deep_squat_path.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/deep_squat_repository.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('deep_squat_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  test('the step worked on is the easiest one not marked easy', () async {
    final repository = DeepSquatRepository(database);
    Future<DeepSquatPath> path() => repository.watchPath().first;

    expect((await path()).currentStep, DeepSquatStep.holdPost);

    await repository.markEasy(DeepSquatStep.holdPost);
    await repository.markEasy(DeepSquatStep.holdPost);
    await repository.markEasy(DeepSquatStep.flatFeet);
    expect((await path()).easySince, hasLength(2));
    expect((await path()).currentStep, DeepSquatStep.heelsRaised);

    await repository.unmarkEasy(DeepSquatStep.holdPost);
    expect((await path()).currentStep, DeepSquatStep.holdPost);

    for (final step in DeepSquatStep.values) {
      await repository.markEasy(step);
    }
    expect((await path()).currentStep, DeepSquatStep.cold);
  });

  test('the longest hold counts only holds at its own step', () async {
    final repository = DeepSquatRepository(database);
    for (final (step, seconds) in [
      (DeepSquatStep.flatFeet, 22),
      (DeepSquatStep.flatFeet, 14),
      (DeepSquatStep.holdPost, 40),
    ]) {
      await repository.saveHold(step, Duration(seconds: seconds));
    }

    final path = await repository.watchPath().first;
    expect(
      path.longestHoldAt(DeepSquatStep.flatFeet),
      const Duration(seconds: 22),
    );
    expect(path.longestHoldAt(DeepSquatStep.cold), isNull);
  });
}

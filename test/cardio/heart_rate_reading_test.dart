import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite3_common.dart' show ResultSet, Row;
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/health_permission_status.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/health_kit_bridge.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';

import '../support/fake_health_kit_bridge.dart';

/// Apple Health on a phone that has not shown the access sheet to this install
/// until [requestAuthorization] runs.
class _HealthBeforeAccess() extends FakeHealthKitBridge {
  bool _wasAsked = false;
  int reads = 0;

  @override
  Future<HealthPermissionStatus> requestAuthorization() {
    _wasAsked = true;
    return super.requestAuthorization();
  }

  @override
  Future<List<CardioHeartRateSample>> fetchCardioHeartRateForZones({
    required String workoutId,
    required String externalWorkoutId,
    required DateTime endedAt,
  }) async {
    reads++;
    if (!_wasAsked) throw AppleHealthUnreadable.accessNotAsked;
    return [
      for (var sampleIndex = 0; sampleIndex < 3; sampleIndex++)
        CardioHeartRateSample.fromHealthKit(
          workoutId: workoutId,
          sampleIndex: sampleIndex,
          timestamp: DateTime.utc(2026, 3, 1, 8, 0, sampleIndex * 5),
          bpm: 120,
        ),
    ];
  }
}

/// What iOS answers when heart rate is turned off for the app.
class _EmptyHealth() extends FakeHealthKitBridge {
  @override
  Future<List<CardioHeartRateSample>> fetchCardioHeartRateForZones({
    required String workoutId,
    required String externalWorkoutId,
    required DateTime endedAt,
  }) async => const [];
}

/// The app's database type over a scratch one.
class _ScratchPowerSync(final SqliteDatabase _scratch)
    extends Fake
    implements PowerSyncDatabase {
  @override
  Future<ResultSet> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) => _scratch.execute(sql, parameters);

  @override
  Future<Row?> getOptional(String sql, [List<Object?> parameters = const []]) =>
      _scratch.getOptional(sql, parameters);

  @override
  Future<T> writeTransaction<T>(
    Future<T> Function(SqliteWriteContext transaction) callback, {
    Duration? lockTimeout,
  }) => _scratch.writeTransaction(callback, lockTimeout: lockTimeout);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory emptySnapshot;
  late SqliteDatabase database;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('heart_rate_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    await database.execute(
      'INSERT INTO cardio_workouts (id, external_workout_id, activity_type, '
      'started_at, ended_at, duration_seconds) VALUES '
      "('ride', 'health-ride', 'indoorCycle', '2026-05-01 08:00:00.000Z', "
      "'2026-05-01 08:10:00.000Z', 600)",
    );
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  test('says access was never asked for at once, and reads the heart rate as '
      'soon as it has been', () async {
    final health = _HealthBeforeAccess();
    final container = ProviderContainer(
      overrides: [
        powerSyncDatabaseProvider.overrideWithValue(
          AsyncValue.data(_ScratchPowerSync(database)),
        ),
        healthKitBridgeProvider.overrideWithValue(health),
      ],
    );
    addTearDown(container.dispose);
    final readings = <AsyncValue<List<CardioHeartRateSample>>>[];
    container.listen(
      cardioHeartRateSamplesProvider('ride'),
      (_, reading) => readings.add(reading),
      fireImmediately: true,
    );

    await expectLater(
      container.read(cardioHeartRateSamplesProvider('ride').future),
      throwsA(AppleHealthUnreadable.accessNotAsked),
    );
    // Longer than Riverpod's first retries, which would read again.
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(readings.last.isLoading, isFalse);
    expect(health.reads, 1);

    await container
        .read(healthKitPermissionProvider.notifier)
        .requestAuthorization();
    final samples = await container.read(
      cardioHeartRateSamplesProvider('ride').future,
    );
    expect(samples, hasLength(3));
  });

  test('computing zones before access was asked for leaves the workout to be '
      'computed later', () async {
    final repository = CardioRepositoryPowerSync(database);
    final health = _HealthBeforeAccess();

    final before = await repository.backfillMissingZonesNewestFirst(health);
    expect(before.failureMessage, AppleHealthUnreadable.accessNotAsked.message);
    expect(await repository.watchWorkoutsMissingMetricsCount().first, 1);

    await health.requestAuthorization();
    final after = await repository.backfillMissingZonesNewestFirst(health);
    expect(after.failureMessage, isNull);
    final ride = (await repository.getWorkout('ride'))!;
    expect(ride.zoneTime.zone2, 10);
  });

  group('a workout stored before cardio points were weighed exactly', () {
    late CardioRepositoryPowerSync repository;

    setUp(() async {
      repository = CardioRepositoryPowerSync(database);
      await database.execute(
        'INSERT INTO cardio_computed_metrics (id, zone1_seconds, '
        'zone2_seconds, zone3_seconds, zone4_seconds, zone5_seconds, '
        "has_hr_samples, hr_sample_count) VALUES ('ride', 0, 10, 0, 0, 0, 1, 3)",
      );
    });

    Future<void> expectWeightedCardioSeconds(int seconds) async {
      final ride = (await repository.getWorkout('ride'))!;
      final day = (await repository.watchCalendarDays().first).single;
      expect(ride.zoneTime.zone2, 10);
      expect(ride.zoneTime.weightedCardioSeconds, seconds);
      expect(day.zoneTime.weightedCardioSeconds, seconds);
    }

    test('is weighed again from Apple Health', () async {
      final health = _HealthBeforeAccess();
      await repository.weighCardioPointsByExactHeartRate(health);
      await expectWeightedCardioSeconds(10);

      await health.requestAuthorization();
      await repository.weighCardioPointsByExactHeartRate(health);
      // 10 seconds at 120 bpm.
      await expectWeightedCardioSeconds(8);

      final readsOnceWeighed = health.reads;
      await repository.weighCardioPointsByExactHeartRate(health);
      expect(health.reads, readsOnceWeighed);
    });

    test(
      'keeps its zone totals when Apple Health answers with nothing',
      () async {
        await repository.weighCardioPointsByExactHeartRate(_EmptyHealth());
        await expectWeightedCardioSeconds(10);
      },
    );
  });

  test('tells the reasons Apple Health cannot be read from a failed '
      'read', () async {
    const channel = MethodChannel('com.workouts/health_kit');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> read() => HealthKitBridge().fetchCardioHeartRateForZones(
      workoutId: 'ride',
      externalWorkoutId: 'health-ride',
      endedAt: DateTime.utc(2026, 3, 1, 9),
    );

    // The Mac has no such channel.
    await expectLater(read, throwsA(AppleHealthUnreadable.notOnThisDevice));
    for (final (code, expected) in [
      ('health_data_locked', AppleHealthUnreadable.phoneLocked),
      ('health_access_not_asked', AppleHealthUnreadable.accessNotAsked),
      ('health_data_unavailable', AppleHealthUnreadable.notOnThisDevice),
      ('fetch_zones_hr_failed', isA<PlatformException>()),
    ]) {
      messenger.setMockMethodCallHandler(
        channel,
        (_) => throw PlatformException(code: code),
      );
      await expectLater(read, throwsA(expected), reason: code);
    }
  });
}

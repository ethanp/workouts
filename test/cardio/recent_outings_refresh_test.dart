import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite3_common.dart' show ResultSet, Row;
import 'package:powersync/sqlite_async.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/models/cardio_workout_fingerprint.dart';
import 'package:workouts/models/health_data_inventory.dart';
import 'package:workouts/models/apple_health_cardio_listing.dart';
import 'package:workouts/models/health_permission_status.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';

import '../support/fake_health_kit_bridge.dart';

class _AppleHealth() extends FakeHealthKitBridge {
  List<Map<String, dynamic>> recorded = [];
  Object? failure;
  Completer<void>? held;
  int listings = 0;
  int accessRequests = 0;

  @override
  Future<HealthPermissionStatus> requestAuthorization() {
    accessRequests++;
    return super.requestAuthorization();
  }

  @override
  Future<AppleHealthCardioListing> importCardioWorkouts({
    int maxWorkouts = 0,
    bool includeRoute = true,
    int maxRoutePoints = 1500,
    bool includeHeartRateSeries = true,
    bool includeAssociatedSeries = true,
    List<CardioWorkoutFingerprint> skipUnchanged = const [],
    required void Function(HealthInventoryInspectProgress progress) onProgress,
    required Future<void> Function(Map<String, dynamic> workout) onWorkout,
  }) async {
    listings++;
    await held?.future;
    if (failure case final problem?) throw problem;
    for (final workout in recorded) {
      await onWorkout(workout);
    }
    return AppleHealthCardioListing(
      listedCount: recorded.length,
      seenExternalIds: [
        for (final workout in recorded) workout['externalWorkoutId'] as String,
      ],
    );
  }
}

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
  Stream<ResultSet> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = const Duration(milliseconds: 30),
    Iterable<String>? triggerOnTables,
  }) => _scratch.watch(
    sql,
    parameters: parameters,
    throttle: throttle,
    triggerOnTables: triggerOnTables,
  );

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
  late _AppleHealth health;
  late ProviderContainer container;

  Map<String, dynamic> recording(String id, {int hoursAgo = 1}) {
    final end = clock.now().subtract(Duration(hours: hoursAgo));
    return {
      'externalWorkoutId': id,
      'activityType': 'outdoorWalk',
      'startDate': end
          .subtract(const Duration(minutes: 1))
          .toUtc()
          .toIso8601String(),
      'endDate': end.toUtc().toIso8601String(),
      'durationSeconds': 60,
    };
  }

  Future<Set<String>> stored() async => {
    for (final row in await database.execute(
      'SELECT external_workout_id FROM cardio_workouts',
    ))
      row['external_workout_id'] as String,
  };
  CardioImportController controller() =>
      container.read(cardioImportControllerProvider.notifier);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    emptySnapshot = await Directory.systemTemp.createTemp('outings_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    await database.execute(
      'INSERT INTO cardio_workouts (id, external_workout_id, activity_type, '
      'started_at, ended_at, duration_seconds) VALUES '
      "('old', 'old-ride', 'indoorCycle', '2026-05-01 08:00:00.000Z', "
      "'2026-05-01 08:10:00.000Z', 600)",
    );
    health = _AppleHealth();
    container = ProviderContainer(
      overrides: [
        powerSyncDatabaseProvider.overrideWithValue(
          AsyncValue.data(_ScratchPowerSync(database)),
        ),
        healthKitBridgeProvider.overrideWithValue(health),
        postgrestUrlProvider.overrideWithValue(''),
        postgrestClientProvider.overrideWithValue(
          PostgrestClient(
            token: () => '',
            httpClient: MockClient(
              (_) async => throw StateError('no server in this test'),
            ),
          ),
        ),
      ],
    );
    container.listen(cardioImportControllerProvider, (_, _) {});
    await container.read(cardioImportControllerProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  test('adds a new walk, keeps workouts Health did not list, and never asks '
      'for access', () async {
    health.recorded = [recording('walk')];
    await controller().addRecentOutings();
    expect(await stored(), {'old-ride', 'walk'});
    expect(health.accessRequests, 0);
  });

  test('a deleted walk stays deleted while newer ones still arrive', () async {
    health.recorded = [recording('walk')];
    await controller().addRecentOutings();
    await database.execute(
      "DELETE FROM cardio_workouts WHERE external_workout_id = 'walk'",
    );
    health.recorded = [recording('walk'), recording('later', hoursAgo: 0)];
    await controller().addRecentOutings();
    await controller().addRecentOutings();
    expect(await stored(), {'old-ride', 'later'});
  });

  test('a locked phone is not reported and the next refresh works', () async {
    final problems = <AppError>[];
    final subscription = errorBus.stream.listen(problems.add);
    addTearDown(subscription.cancel);
    health.failure = AppleHealthUnreadable.phoneLocked;
    await controller().addRecentOutings();
    await pumpEventQueue();
    expect(problems, isEmpty);
    expect(container.read(cardioImportControllerProvider).hasError, isFalse);
    health
      ..failure = null
      ..recorded = [recording('walk')];
    await controller().addRecentOutings();
    expect(await stored(), contains('walk'));
  });

  test('an unexpected refresh failure is offered as an error report', () async {
    final problems = <AppError>[];
    final subscription = errorBus.stream.listen(problems.add);
    addTearDown(subscription.cancel);
    health.failure = StateError('broken');
    await controller().addRecentOutings();
    await pumpEventQueue();
    expect(
      problems.single.message,
      'Add recent walks and runs: ${health.failure}',
    );
    expect(container.read(cardioImportControllerProvider).hasError, isFalse);
  });

  test('a failed full sync can be retried', () async {
    health.failure = StateError('interrupted');
    await controller().importRecentWorkouts();
    expect(container.read(cardioImportControllerProvider).hasError, isTrue);
    await controller().importRecentWorkouts();
    expect(health.listings, 2);
  });

  test(
    'a full sync waits for the refresh instead of sharing its stream',
    () async {
      health
        ..held = Completer<void>()
        ..recorded = [recording('walk')];
      final refresh = controller().addRecentOutings();
      while (health.listings == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final fullSync = controller().importRecentWorkouts();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(health.listings, 1);
      health.held!.complete();
      await refresh;
      await fullSync;
      expect(health.listings, 2);
      // The full sync, unlike the refresh, drops what Health no longer lists.
      expect(await stored(), {'walk'});
    },
  );
}

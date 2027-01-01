import 'dart:io';

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/uncounted_stretch.dart';
import 'package:workouts/services/powersync/powersync_mappers.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/heart_rate_samples_repository_powersync.dart';
import 'package:workouts/services/repositories/session/session_clock_store.dart';

const _quarterHour = Duration(minutes: 15);

extension on Session {
  Session cutBack(Duration length, {required DateTime now}) =>
      withClockCutSince(instantCountingBack(length, now: now), now: now);
}

void main() {
  final DateTime startedAt = DateTime(2026, 6, 17, 12);
  DateTime minute(int minutes) => startedAt.add(Duration(minutes: minutes));
  Session session({
    DateTime? pausedAt,
    Duration paused = Duration.zero,
    List<UncountedStretch> stretches = const [],
    DateTime? started,
  }) => Session(
    id: 'session',
    templateId: 'template',
    startedAt: started ?? startedAt,
    blocks: const [],
    isPaused: pausedAt != null,
    pausedAt: pausedAt,
    totalPausedDuration: paused,
    uncountedStretches: stretches,
  );

  group('cutting the clock', () {
    test('takes the minutes before now off the clock', () {
      final Session cut = session().cutBack(_quarterHour, now: minute(40));

      expect(cut.elapsedAt(minute(40)), const Duration(minutes: 25));
      expect(cut.uncountedStretches.single.from, minute(25));
      expect(cut.uncountedStretches.single.to, minute(40));
    });

    test('twice in a row takes twice as much', () {
      final Session cut = session()
          .cutBack(_quarterHour, now: minute(40))
          .cutBack(_quarterHour, now: minute(40));

      expect(cut.elapsedAt(minute(40)), const Duration(minutes: 10));
      expect(cut.uncountedStretches.single.from, minute(10));
    });

    test('steps over a pause inside the window', () {
      final Session cut = session(
        paused: const Duration(minutes: 5),
        stretches: [
          UncountedStretch(
            from: minute(30),
            to: minute(35),
            removesHeartRate: false,
          ),
        ],
      ).cutBack(_quarterHour, now: minute(40));

      expect(cut.elapsedAt(minute(40)), const Duration(minutes: 20));
      expect(cut.uncountedStretches.single.from, minute(20));
      expect(cut.totalPausedDuration, const Duration(minutes: 20));
    });

    test('while paused takes the time before the pause', () {
      final Session cut = session(pausedAt: minute(30))
          .cutBack(_quarterHour, now: minute(40));

      expect(cut.elapsedAt(minute(50)), _quarterHour);
      expect(cut.uncountedStretches.single.to, minute(30));
    });

    test('never takes more than the clock shows', () {
      final Session cut = session().cutBack(_quarterHour, now: minute(5));

      expect(cut.elapsedAt(minute(5)), Duration.zero);
      expect(cut.uncountedStretches.single.from, startedAt);
    });
  });

  group('cutting since a time of day', () {
    test('reaches back to the start of a pause it lands in', () {
      final Session cut = session(
        paused: const Duration(minutes: 10),
        stretches: [
          UncountedStretch(
            from: minute(20),
            to: minute(30),
            removesHeartRate: false,
          ),
        ],
      ).withClockCutSince(minute(25), now: minute(40));

      expect(cut.elapsedAt(minute(40)), const Duration(minutes: 20));
      expect(cut.uncountedStretches.single.from, minute(20));
    });

    test('finds only times the session saw', () {
      DateTime? at(int hour, int minutePast) =>
          session().instantAtClockTime(hour, minutePast, now: minute(40));

      expect(at(12, 25), minute(25));
      expect(at(12, 0), startedAt);
      expect(at(11, 59), isNull);
      expect(at(12, 41), isNull);
    });

    test('finds a time before midnight in a session that crosses it', () {
      final lateStart = DateTime(2026, 6, 17, 23, 50);

      expect(
        session(started: lateStart)
            .instantAtClockTime(23, 55, now: DateTime(2026, 6, 18, 0, 20)),
        DateTime(2026, 6, 17, 23, 55),
      );
    });
  });

  group('saved heart rate', () {
    late Directory emptySnapshot;
    late SqliteDatabase database;
    late HeartRateSamplesRepository heartRate;
    final DateTime started = clock.now().subtract(const Duration(minutes: 40));

    setUp(() async {
      emptySnapshot = await Directory.systemTemp.createTemp('cut_time_test');
      database = await RealDataSnapshot(emptySnapshot).openWith(schema);
      heartRate = HeartRateSamplesRepository(database);
      await database.execute(
        'INSERT INTO sessions (id, template_id, started_at) VALUES (?, ?, ?)',
        ['session', 'template', started.toUtc().toIso8601String()],
      );
    });

    tearDown(() async {
      await database.close();
      await emptySnapshot.delete(recursive: true);
    });

    Future<void> read(int minutesIn) => heartRate.addSample(
      HeartRateSample(
        id: 'sample-$minutesIn',
        sessionId: 'session',
        timestamp: started.add(Duration(minutes: minutesIn)).toUtc(),
        bpm: 90,
        source: 'watch',
      ),
    );

    Future<List<String>> savedIds() async => [
      for (final sampleRow in await database.getAll(
        'SELECT id FROM heart_rate_samples ORDER BY julianday(timestamp)',
      ))
        sampleRow['id'] as String,
    ];

    test(
      'of the cut time is deleted, and refused when it arrives late',
      () async {
        await read(10);
        await read(30);

        await SessionClockStore(database).cut(
          session(started: started),
          since: clock.now().subtract(_quarterHour),
        );
        await read(35);
        await read(20);
        await read(41);

        expect(await savedIds(), ['sample-10', 'sample-20', 'sample-41']);
        final sessionRow = await database.get('SELECT * FROM sessions');
        expect(
          sessionRow['total_paused_duration_seconds'],
          closeTo(15 * 60, 2),
        );
        expect(
          uncountedStretchesFromColumn(sessionRow['uncounted_stretches']),
          hasLength(1),
        );
      },
    );

    test('of a pause is still saved', () async {
      final paused = session(
        started: started,
        pausedAt: started.add(const Duration(minutes: 30)),
      );

      await SessionClockStore(database).resume(paused);
      await read(35);

      expect(await savedIds(), ['sample-35']);
    });
  });
}

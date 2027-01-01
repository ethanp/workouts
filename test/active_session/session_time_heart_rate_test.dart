import 'dart:io';

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/uncounted_stretch.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/heart_rate_samples_repository_powersync.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';
import 'package:workouts/widgets/heart_rate_and_speed_chart.dart';

import '../support/rendered_screen.dart';

void main() {
  final startedAt = DateTime.utc(2026, 6, 17, 12);
  DateTime minute(num minutes) =>
      startedAt.add(Duration(seconds: (minutes * 60).round()));

  // Readings from minute 12, a pause the Watch kept reporting through, ten
  // minutes back at it with no readings, a second pause, then readings again.
  final session = Session(
    id: 'session',
    templateId: 'template',
    startedAt: startedAt,
    blocks: const [],
    totalPausedDuration: const Duration(minutes: 37),
    uncountedStretches: [
      UncountedStretch(
        from: minute(18),
        to: minute(48),
        removesHeartRate: false,
      ),
      UncountedStretch(
        from: minute(58),
        to: minute(65),
        removesHeartRate: false,
      ),
    ],
  );

  HeartRateSample reading(double atMinute, int bpm) => HeartRateSample(
    id: 'at-$atMinute',
    sessionId: 'session',
    timestamp: minute(atMinute),
    bpm: bpm,
    source: 'watch',
  );

  final samples = [
    for (var tick = 0; tick < 72; tick++)
      reading(12 + tick / 12, 70 + (tick * 7) % 25),
    for (var tick = 0; tick < 156; tick++)
      reading(18 + tick / 12, tick == 150 ? 130 : 90 + tick % 9),
    for (var tick = 0; tick < 48; tick++)
      reading(65 + tick / 12, 80 + (tick * 5) % 37),
  ];

  test('session time leaves pauses out', () {
    expect(session.clock.timeAt(minute(12)), const Duration(minutes: 12));
    expect(session.clock.timeAt(minute(30)), isNull);
    expect(session.clock.timeAt(minute(48)), const Duration(minutes: 18));
    expect(session.clock.timeAt(minute(65)), const Duration(minutes: 28));
    expect(session.clock.timeAt(minute(-1)), isNull);
  });

  test('nothing after a running pause began counts', () {
    final paused = session.copyWith(isPaused: true, pausedAt: minute(70));

    expect(paused.clock.counts(minute(69)), isTrue);
    expect(paused.clock.counts(minute(71)), isFalse);
  });

  group('finishing while paused', () {
    late Directory emptySnapshot;
    late SqliteDatabase database;

    setUp(() async {
      emptySnapshot = await Directory.systemTemp.createTemp('session_time');
      database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    });

    tearDown(() async {
      await database.close();
      await emptySnapshot.delete(recursive: true);
    });

    test('leaves paused readings out of the session, its average and its '
        'maximum', () async {
      final DateTime began = clock.now().toUtc().subtract(
        const Duration(hours: 30),
      );
      DateTime at(int minutes) => began.add(Duration(minutes: minutes));
      await database.execute(
        'INSERT INTO sessions (id, template_id, started_at, updated_at, '
        'paused_at, total_paused_duration_seconds) VALUES (?, ?, ?, ?, ?, 0)',
        [
          'session',
          'template',
          began.toIso8601String(),
          at(20).toIso8601String(),
          at(20).toIso8601String(),
        ],
      );
      await database.execute(
        "INSERT INTO session_blocks (id, session_id) VALUES ('block', "
        "'session')",
      );
      await database.execute(
        'INSERT INTO session_set_logs (id, block_id, logged_at) '
        "VALUES ('set', 'block', ?)",
        [at(40).toIso8601String()],
      );
      final heartRate = HeartRateSamplesRepository(database);
      for (final (minutesIn, bpm) in [(5, 80), (10, 100), (30, 180)]) {
        await heartRate.addSample(
          HeartRateSample(
            id: 'sample-$minutesIn',
            sessionId: 'session',
            timestamp: at(minutesIn),
            bpm: bpm,
            source: 'watch',
          ),
        );
      }

      await LeftOpenSessions(database)
          .settle(now: clock.now(), lastSyncedAt: null);

      final sessionRow = await database.get('SELECT * FROM sessions');
      expect(sessionRow['average_heart_rate'], 90);
      expect(sessionRow['max_heart_rate'], 100);
      expect(sessionRow['total_paused_duration_seconds'], closeTo(20 * 60, 2));
      expect(
        (await heartRate.fetchCountedReadings('session'))
            .map((reading) => reading.bpm),
        [80, 100],
      );
    });
  });

  testWidgets('the chart of a paused and resumed session', (tester) async {
    await showWorkoutsScreen(
      tester,
      home: Material(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 150,
              child: HeartRateAndSpeedChart(
                samples: samples,
                sessionClock: session.clock,
              ),
            ),
          ),
        ),
      ),
      body: (rendered) async => rendered.capture('session_time_heart_rate'),
    );
  });
}

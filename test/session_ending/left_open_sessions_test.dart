import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  final DateTime now = DateTime.utc(2026, 6, 17, 12);

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('left_open_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  DateTime hoursAgo(num hours) =>
      now.subtract(Duration(minutes: (hours * 60).round()));

  Future<void> openSession(
    String id, {
    required DateTime startedAt,
    DateTime? lastChangedAt,
    DateTime? pausedAt,
    int pausedSeconds = 0,
    int loggedSets = 0,
    String? notes,
  }) async {
    await database.execute(
      'INSERT INTO sessions (id, template_id, started_at, updated_at, '
      'paused_at, total_paused_duration_seconds, notes) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        'made-up-template',
        startedAt.toIso8601String(),
        (lastChangedAt ?? startedAt).toIso8601String(),
        pausedAt?.toIso8601String(),
        pausedSeconds,
        notes,
      ],
    );
    await database.execute(
      'INSERT INTO session_blocks (id, session_id, block_index, type) '
      "VALUES (?, ?, 0, 'strength')",
      ['$id-block', id],
    );
    for (var setIndex = 0; setIndex < loggedSets; setIndex++) {
      await database.execute(
        'INSERT INTO session_set_logs (id, block_id, exercise_id, set_index, '
        'reps) VALUES (?, ?, ?, ?, 5)',
        ['$id-set-$setIndex', '$id-block', 'made-up-exercise', setIndex],
      );
    }
  }

  Future<SettledSessions> settle({DateTime? lastSyncedAt}) =>
      LeftOpenSessions(database)
          .settle(now: now, lastSyncedAt: lastSyncedAt ?? now);

  Future<Map<String, Object?>?> session(String id) =>
      database.getOptional('SELECT * FROM sessions WHERE id = ?', [id]);

  Future<int> setCount() async =>
      (await database.get(
            'SELECT COUNT(*) AS set_count FROM session_set_logs',
          ))['set_count']
          as int;

  test('an old session with sets is completed as of its last set', () async {
    await openSession(
      'old',
      startedAt: hoursAgo(30),
      lastChangedAt: hoursAgo(29),
      pausedSeconds: 600,
      loggedSets: 2,
      notes: 'kept',
    );
    await database.execute(
      'INSERT INTO heart_rate_samples (id, session_id, timestamp, bpm) '
      "VALUES ('sample', 'old', ?, 120)",
      [hoursAgo(29.5).toIso8601String()],
    );

    final SettledSessions settled = await settle();

    expect(settled.finishedIds, ['old']);
    expect(settled.resumableId, isNull);
    final Map<String, Object?> row = (await session('old'))!;
    expect(DateTime.parse(row['completed_at']! as String), hoursAgo(29));
    expect(row['duration_seconds'], 50 * 60);
    expect(row['average_heart_rate'], 120);
    expect(row['notes'], 'kept');
    expect(await setCount(), 2);
  });

  test('Finish tapped late ends the session at its last set', () async {
    await openSession('late', startedAt: hoursAgo(6), loggedSets: 1);
    Future<DateTime> endWithLastSetAt(num hours) async {
      await database.execute('UPDATE session_set_logs SET logged_at = ?', [
        hoursAgo(hours).toIso8601String(),
      ]);
      return LeftOpenSessions(database)
          .endWhenFinishedAt(now, sessionId: 'late');
    }

    expect(await endWithLastSetAt(5), hoursAgo(5));
    expect(await endWithLastSetAt(1), now);
    expect(await endWithLastSetAt(0.1), now);
  });

  test('Finish ends the session now when no set has a time', () async {
    await openSession('untimed', startedAt: hoursAgo(6), loggedSets: 1);

    expect(
      await LeftOpenSessions(database)
          .endWhenFinishedAt(now, sessionId: 'untimed'),
      now,
    );
  });

  test('a pause after the last set does not shorten the session', () async {
    await openSession(
      'paused later',
      startedAt: hoursAgo(30),
      lastChangedAt: hoursAgo(20),
      pausedSeconds: 5 * 60 * 60,
      loggedSets: 1,
    );
    await database.execute('UPDATE session_set_logs SET logged_at = ?', [
      hoursAgo(29).toIso8601String(),
    ]);

    await settle();

    expect((await session('paused later'))!['duration_seconds'], 60 * 60);
  });

  test('the last set ends the session, however late it was changed', () async {
    await openSession(
      'closed later',
      startedAt: hoursAgo(30),
      lastChangedAt: hoursAgo(20),
      loggedSets: 2,
    );
    // The server's format sorts before the app's as text, so this also checks
    // that the latest set is picked by time.
    await database.execute(
      'UPDATE session_set_logs SET logged_at = ? WHERE set_index = 0',
      [hoursAgo(29.5).toIso8601String()],
    );
    await database.execute(
      'UPDATE session_set_logs SET logged_at = ? WHERE set_index = 1',
      [hoursAgo(29).toIso8601String().replaceFirst('T', ' ')],
    );

    await settle();

    final Map<String, Object?> row = (await session('closed later'))!;
    expect(DateTime.parse(row['completed_at']! as String), hoursAgo(29));
    expect(row['duration_seconds'], 60 * 60);
  });

  test('time paused after the last set does not count', () async {
    await openSession(
      'left paused',
      startedAt: hoursAgo(30),
      lastChangedAt: hoursAgo(28),
      pausedAt: hoursAgo(29),
      loggedSets: 1,
    );

    await settle();

    final Map<String, Object?> row = (await session('left paused'))!;
    expect(row['duration_seconds'], 60 * 60);
    expect(row['paused_at'], isNull);
  });

  test('reads times stored the way the server writes them', () async {
    await database.execute(
      'INSERT INTO sessions (id, template_id, started_at, updated_at) VALUES '
      "('synced', 't', '2026-06-16 09:00:00.000000Z', "
      "'2026-06-16 09:40:00.000000Z')",
    );
    await database.execute(
      "INSERT INTO session_blocks (id, session_id) VALUES ('b', 'synced')",
    );
    await database.execute(
      "INSERT INTO session_set_logs (id, block_id) VALUES ('s', 'b')",
    );

    await settle();

    expect((await session('synced'))!['duration_seconds'], 40 * 60);
  });

  test('only the newest of several recent sessions is offered, and the others '
      'are left as they are', () async {
    await openSession('elsewhere', startedAt: hoursAgo(3), loggedSets: 1);
    await openSession('empty elsewhere', startedAt: hoursAgo(2));
    await openSession('newest', startedAt: hoursAgo(1));

    final SettledSessions settled = await settle();

    expect(settled.resumableId, 'newest');
    expect(settled.finishedIds, isEmpty);
    for (final id in ['elsewhere', 'empty elsewhere', 'newest']) {
      expect((await session(id))!['completed_at'], isNull, reason: id);
    }
  });

  test('a long-running session changed recently is still resumable', () async {
    await openSession(
      'long',
      startedAt: hoursAgo(20),
      lastChangedAt: hoursAgo(1),
      loggedSets: 1,
    );

    expect((await settle()).resumableId, 'long');
  });

  test('looking for the open session changes nothing', () async {
    await openSession('old', startedAt: hoursAgo(40));
    final sessions = LeftOpenSessions(database);
    expect(await sessions.resumableId(now: now), isNull);

    await openSession('paused', startedAt: hoursAgo(2), pausedAt: hoursAgo(1));
    expect(await sessions.resumableId(now: now), 'paused');
    expect(await session('old'), isNotNull);
  });

  test('an old session without sets is discarded once synced past the '
      'window, and kept until then', () async {
    await openSession('empty', startedAt: hoursAgo(40));

    await LeftOpenSessions(database).settle(now: now, lastSyncedAt: null);
    expect(await session('empty'), isNotNull);
    await settle(lastSyncedAt: hoursAgo(39));
    expect(await session('empty'), isNotNull);

    await settle();
    expect(await session('empty'), isNull);
  });

  test('no number of launches loses a session with sets', () async {
    for (final (index, hours) in [1, 2, 13, 50, 500].indexed) {
      await openSession('s$index', startedAt: hoursAgo(hours), loggedSets: 3);
    }

    await settle();
    await settle();

    expect(await setCount(), 15);
    expect((await database.get('SELECT COUNT(*) AS n FROM sessions'))['n'], 5);
  });
}

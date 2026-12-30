import 'dart:convert';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart' show PowerSyncDatabase;
import 'package:powersync/sqlite_async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/agent_api/agent_api_session_routes.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/session/session_block_swap.dart';
import 'package:workouts/services/repositories/session/session_hydrator.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

class _OpenDatabase() extends Fake implements PowerSyncDatabase;

class _OneSession(final SqliteDatabase database)
    extends Fake
    implements SessionRepositoryPowerSync {
  bool isOpen = true;
  late final SessionHydrator _hydrator = SessionHydrator(database);

  @override
  Future<Session?> fetchOpenSession() async =>
      isOpen ? await _hydrator.fetchSessionById('session') : null;

  @override
  Future<Session> replaceBlock(
    Session session,
    String blockId,
    WorkoutBlock plan,
  ) async {
    await SessionBlockSwap(database)
        .replace(session: session, blockId: blockId, plan: plan);
    return _hydrator.fetchSessionById(session.id);
  }
}

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late _OneSession repository;
  late Router router;

  /// A warm-up, a circuit of two rounds, then a cooldown. Each holds a
  /// one-sided row of 3 sets and a press of 3.
  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('block_swap_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    repository = _OneSession(database);
    await database.execute(
      "INSERT INTO sessions (id, template_id, started_at) "
      "VALUES ('session', 'template', '2026-06-01T10:00:00Z')",
    );
    await database.execute(
      "INSERT INTO exercises (id, name, modality, set_metrics_style, sidedness)"
      " VALUES ('row', 'Made-up Row', 'reps', 'repsOnly', 'oneSideAtATime'), "
      "('press', 'Made-up Press', 'reps', 'repsOnly', 'together')",
    );
    for (final (index, (id, type, round)) in const [
      ('warmup', 'warmup', null),
      ('first', 'strength', 1),
      ('second', 'strength', 2),
      ('cooldown', 'cooldown', null),
    ].indexed) {
      await database.execute(
        'INSERT INTO session_blocks (id, session_id, block_index, type, '
        'target_duration_seconds, round_index, total_rounds) '
        "VALUES (?, 'session', ?, ?, 600, ?, ?)",
        [id, index, type, round, round == null ? null : 2],
      );
      for (final (position, exercise) in const ['row', 'press'].indexed) {
        await database.execute(
          'INSERT INTO session_block_exercises (id, block_id, exercise_id, '
          "exercise_index, prescription, planned_sets) VALUES (?, ?, ?, ?, '', "
          "?)",
          [
            '$id-$exercise',
            id,
            exercise,
            position,
            jsonEncode(List.filled(3, {'type': 'working', 'reps': 8})),
          ],
        );
      }
    }
    final container = ProviderContainer(
      overrides: [
        powerSyncDatabaseProvider.overrideWith((ref) async => _OpenDatabase()),
        sessionRepositoryPowerSyncProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    router = Router();
    AgentApiSessionRoutes(container: container).mount(router);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<void> log(String blockId, String exerciseId, int sets) async {
    for (var index = 0; index < sets; index++) {
      await database.execute(
        'INSERT INTO session_set_logs (id, block_id, exercise_id, set_index, '
        "reps, logged_at) VALUES (?, ?, ?, ?, 8, '2026-06-01T10:05:00Z')",
        ['$blockId-$exerciseId-$index', blockId, exerciseId, index],
      );
    }
  }

  Map<String, Object?> plan(List<String> names, {int rounds = 2}) => {
    'title': 'At home',
    'type': 'core',
    'targetSeconds': 900,
    'rounds': rounds,
    'exercises': [
      for (final name in names)
        {'name': name, 'reps': 5, 'sets': 2, 'restSeconds': 30},
    ],
  };

  Future<Response> swap(String blockId, Map<String, Object?> block) =>
      router.call(
        Request(
          'PUT',
          Uri.parse('http://localhost/session/blocks/$blockId'),
          body: jsonEncode(block),
        ),
      );

  Future<Session> stored() =>
      SessionHydrator(database).fetchSessionById('session');
  List<String> namesIn(SessionBlock block) => [
    for (final exercise in block.exercises) exercise.name,
  ];

  test('every round changes and the other blocks stay as they were', () async {
    final before = await stored();
    final reply = await swap('second', plan(['Made-up Press', 'New Carry']));
    expect(reply.statusCode, 200);

    final after = await stored();
    expect(after.blocks.map((block) => block.id), [
      'warmup',
      'first',
      'second',
      'cooldown',
    ]);
    for (final round in after.blocks.sublist(1, 3)) {
      expect(namesIn(round), ['Made-up Press', 'New Carry']);
      expect(round.type, WorkoutBlockType.core);
      expect(round.exercises.map((exercise) => exercise.plannedSets.length), [
        2,
        2,
      ]);
    }
    expect(after.blocks[2].roundLabel, 'Round 2 of 2');
    expect(after.blocks.first, before.blocks.first);
    expect(after.blocks.last, before.blocks.last);
    // The same exercise keeps its library row and its place in the block's.
    expect(after.blocks[1].exercises.first.id, 'press');
  });

  test('logged sets stay, cut to what was done or on the new plan', () async {
    await log('first', 'row', 3);
    await log('first', 'press', 1);
    await swap('first', plan(['New Carry', 'Made-up Press']));

    final [_, first, second, _] = (await stored()).blocks;
    expect(namesIn(first), ['Made-up Row', 'New Carry', 'Made-up Press']);
    // Three logs of a one-sided exercise are one and a half sets.
    expect(first.exercises.first.plannedSets, hasLength(2));
    expect(first.exercises.last.plannedSets.first.reps, 5);
    expect(first.logs, hasLength(4));
    expect(namesIn(second), ['New Carry', 'Made-up Press']);
  });

  test('fewer rounds drops only rounds with nothing logged', () async {
    await log('second', 'press', 1);
    await expectLater(
      swap('first', plan(['New Carry'], rounds: 1)),
      throwsArgumentError,
    );
    expect((await stored()).blocks, hasLength(4));

    await database.execute('DELETE FROM session_set_logs');
    await swap('first', plan(['New Carry'], rounds: 1));
    final blocks = (await stored()).blocks;
    expect(blocks.map((block) => block.id), ['warmup', 'first', 'cooldown']);
    expect(blocks[1].roundLabel, isNull);
    expect(
      await database.getAll(
        "SELECT id FROM session_block_exercises WHERE block_id = 'second'",
      ),
      isEmpty,
    );
  });

  test('rounds can be added only where no block follows', () async {
    await expectLater(
      swap('first', plan(['New Carry'], rounds: 3)),
      throwsArgumentError,
    );
    await swap('cooldown', plan(['New Carry'], rounds: 2));
    final blocks = (await stored()).blocks;
    expect(blocks.map((block) => block.blockIndex), [0, 1, 2, 3, 4]);
    expect(blocks.last.roundLabel, 'Round 2 of 2');
  });

  test('a refused plan changes nothing, new exercises included', () async {
    final before = await stored();
    await expectLater(
      swap('first', plan(['New Carry', 'New Carry'])),
      throwsArgumentError,
    );
    expect(await stored(), before);
    expect(
      await database.getAll(
        "SELECT id FROM exercises WHERE name LIKE 'New Carry%'",
      ),
      isEmpty,
    );
  });

  test('an unknown block or no open session is a 404', () async {
    expect((await swap('gone', plan(['New Carry']))).statusCode, 404);
    repository.isOpen = false;
    expect((await swap('first', plan(['New Carry']))).statusCode, 404);
    final reply = await router.call(
      Request('GET', Uri.parse('http://localhost/session')),
    );
    expect(jsonDecode(await reply.readAsString()), {'session': null});
  });
}

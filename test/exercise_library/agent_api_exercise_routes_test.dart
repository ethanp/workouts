import 'dart:convert';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/agent_api/agent_api_exercise_routes.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late Router router;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('exercises_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    final container = ProviderContainer(
      overrides: [
        libraryExerciseStoreProvider.overrideWithValue(
          LibraryExerciseStore(database),
        ),
        templateRepositoryPowerSyncProvider.overrideWithValue(
          TemplateRepositoryPowerSync(database, waitForFirstSync: () async {}),
        ),
      ],
    );
    addTearDown(container.dispose);
    router = Router();
    AgentApiExerciseRoutes(container: container).mount(router);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<List<dynamic>> send(
    String method, [
    Object? body,
    String path = '/exercises',
  ]) async {
    final Response response = await router.call(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
      ),
    );
    final reply =
        jsonDecode(await response.readAsString()) as Map<String, dynamic>;
    return reply.values.single as List<dynamic>;
  }

  const press = {
    'name': 'Made-up Press',
    'muscleGroup': 'chest',
    'setMetricsStyle': 'repsAndWeight',
    'equipment': 'Dumbbells',
    'cues': ['Feet planted.'],
  };
  Future<void> add(List<Map<String, Object?>> exercises) =>
      send('POST', {'exercises': exercises});
  Future<List<dynamic>> edit(String name, Map<String, Object?> changes) =>
      send('PATCH', {
        'edits': [
          {'exercise': name, 'changes': changes},
        ],
      });

  test('a cue with a count is refused and nothing is changed', () async {
    await add([press]);
    await expectLater(
      edit('Made-up Press', {
        'cues': ['Lower for three seconds.'],
      }),
      throwsArgumentError,
    );
    expect((await send('GET')).single['cues'], ['Feet planted.']);
  });

  test('an added exercise is listed with what was given', () async {
    await add([press]);
    expect((await send('GET')).single, {
      ...press,
      'modality': 'reps',
      'sidedness': 'together',
    });
  });

  test('one bad exercise means none are added', () async {
    await add([press]);
    for (final Map<String, Object?> rejected in [
      {...press, 'name': 'made-up press'},
      {'name': 'No group'},
      {'name': 'Bad group', 'muscleGroup': 'pecs'},
      {'name': 'Typo', 'muscleGroup': 'chest', 'cue': 'x'},
    ]) {
      await expectLater(
        add([
          {'name': 'Fine', 'muscleGroup': 'legs'},
          rejected,
        ]),
        throwsArgumentError,
      );
    }
    expect(await send('GET'), hasLength(1));
  });

  test('an edit changes and clears only the named fields', () async {
    await add([press]);
    await edit('Made-up Press', {'muscleGroup': 'shoulders', 'cues': null});
    expect(
      (await send('GET')).single,
      {
        ...press,
        'modality': 'reps',
        'sidedness': 'together',
        'muscleGroup': 'shoulders',
      }..remove('cues'),
    );
  });

  test('the weight step is kept by other edits and saves, and can be '
      'cleared', () async {
    await add([press]);
    await edit('Made-up Press', {'weightStep': '5 kg', 'weightUnit': 'lb'});
    await edit('Made-up Press', {'equipment': 'Cable stack'});
    await database.writeTransaction(
      (transaction) => LibraryExerciseStore.saveInTransaction(
        transaction,
        const WorkoutExercise(
          id: '',
          name: 'Made-up Press',
          modality: ExerciseModality.reps,
          prescription: '',
        ),
        now: '2026-01-01T00:00:00Z',
      ),
    );
    final listed = (await send('GET')).single;
    expect(listed, containsPair('weightStep', '5 kg'));
    expect(listed, containsPair('weightUnit', 'lb'));

    for (final Map<String, Object?> rejected in [
      {'weightStep': '5'},
      {'weightStep': '0 kg'},
      {'weightUnit': 'stone'},
    ]) {
      await expectLater(edit('Made-up Press', rejected), throwsArgumentError);
    }
    await edit('Made-up Press', {'weightStep': null, 'weightUnit': null});
    final row = await database.get('SELECT * FROM exercises');
    expect(row['weight_step'], isNull);
    expect(row['weight_unit'], isNull);
  });

  test('an unclassified exercise can be classified', () async {
    await database.execute(
      "INSERT INTO exercises (id, name, modality) VALUES ('old', 'Old Move', 'hold')",
    );
    await edit('Old Move', {'muscleGroup': 'core'});
    final row = await database.get('SELECT * FROM exercises');
    expect(row['id'], 'old');
    expect(row['muscle_group'], 'core');
  });

  test('a taken name, an unknown exercise and clearing the group are refused, '
      'and the whole batch is dropped', () async {
    await add([
      press,
      {'name': 'Other', 'muscleGroup': 'legs'},
    ]);
    for (final (String name, Map<String, Object?> changes) in [
      ('Made-up Press', {'name': 'other'}),
      ('Made-up Press', {'muscleGroup': null}),
      ('Nobody', {'muscleGroup': 'legs'}),
    ]) {
      await expectLater(
        send('PATCH', {
          'edits': [
            {
              'exercise': 'Made-up Press',
              'changes': {'muscleGroup': 'back'},
            },
            {'exercise': name, 'changes': changes},
          ],
        }),
        throwsArgumentError,
      );
    }
    expect((await send('GET')).first, containsPair('muscleGroup', 'chest'));
  });

  test('a renamed exercise keeps its row, and its old name can be used '
      'again', () async {
    await add([press]);
    final before = await database.get('SELECT id FROM exercises');
    await edit('Made-up Press', {'name': 'Better Press'});
    final after = await database.get('SELECT id, name FROM exercises');
    expect(after['id'], before['id']);
    expect(after['name'], 'Better Press');

    await add([press]);
    expect(await send('GET'), hasLength(2));
  });

  test('only an unused exercise can be deleted', () async {
    await add([
      press,
      {'name': 'Spare', 'muscleGroup': 'legs'},
      {'name': 'Planned', 'muscleGroup': 'legs'},
      {'name': 'Logged', 'muscleGroup': 'legs'},
    ]);
    for (final (String table, String name) in [
      ('workout_block_exercises', 'Planned'),
      ('session_block_exercises', 'Made-up Press'),
      ('session_set_logs', 'Logged'),
    ]) {
      await database.execute(
        "INSERT INTO $table (id, exercise_id) "
        "SELECT 'used', id FROM exercises WHERE name = ?",
        [name],
      );
    }
    Future<List<dynamic>> delete(List<String> names) =>
        send('POST', {'exercises': names}, '/exercises/delete');

    for (final used in ['Planned', 'Made-up Press', 'Logged', 'Nobody']) {
      await expectLater(delete(['Spare', used]), throwsArgumentError);
    }
    expect(await send('GET'), hasLength(4));
    expect(await delete(['Spare']), ['Spare']);
    expect(await send('GET'), hasLength(3));
  });
}

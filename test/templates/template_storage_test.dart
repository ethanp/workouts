import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/agent_api/agent_api_template_routes.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_template_spec.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/session/session_hydrator.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late Completer<void> firstSync;
  late TemplateRepositoryPowerSync repository;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('templates_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    firstSync = Completer<void>();
    repository = TemplateRepositoryPowerSync(
      database,
      waitForFirstSync: () => firstSync.future,
    );
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  WorkoutTemplate template(
    String id, {
    String exerciseName = 'Goblet Squat',
    String? kind,
    List<String>? looksAfter,
  }) => WorkoutTemplateSpec.decode({
    'name': 'Template $id',
    'blocks': [
      {
        'title': 'Main',
        'type': 'strength',
        'targetSeconds': 600,
        'exercises': [
          {
            'name': exerciseName,
            'reps': 5,
            'restSeconds': 60,
            'trainingKind': ?kind,
            'looksAfter': ?looksAfter,
          },
        ],
      },
    ],
  }, templateId: id);

  Future<List<String>> templateIds() async => [
    for (final row in await database.getAll(
      'SELECT id FROM workout_templates ORDER BY id',
    ))
      row['id'] as String,
  ];

  Future<int> rowCount(String table) async =>
      (await database.get('SELECT COUNT(*) AS n FROM $table'))['n'] as int;

  Future<void> startSession(String sessionId, String templateId) =>
      database.execute(
        'INSERT INTO sessions (id, template_id, started_at) VALUES (?, ?, ?)',
        [sessionId, templateId, clock.now().toUtc().toIso8601String()],
      );

  Future<void> build(String id, {String request = 'something short'}) =>
      repository.createTodaysWorkout(
        template: template(id),
        request: request,
        reason: 'Because.',
      );

  test('reading a stale-looking seed template deletes nothing', () async {
    await repository.saveTemplate(template('seed-template-long-gone'));
    await database.execute(
      "UPDATE workout_block_exercises SET planned_sets = '[]'",
    );
    await startSession('session', 'seed-template-long-gone');

    await repository.fetchTemplates();
    await repository.watchTemplates().first;
    firstSync.complete();
    await pumpEventQueue();

    expect(await templateIds(), ['seed-template-long-gone']);
    expect(await rowCount('sessions'), 1);
    expect(await rowCount('exercises'), 1);
    expect(await rowCount('workout_block_exercises'), 1);
  });

  test('an empty library is not seeded before the first sync', () async {
    expect(await repository.watchTemplates().first, isEmpty);
    await pumpEventQueue();
    expect(await templateIds(), isEmpty);
  });

  test('rows that arrive with the first sync are not seeded over', () async {
    await repository.watchTemplates().first;
    await repository.saveTemplate(template('from-the-server'));
    firstSync.complete();
    await pumpEventQueue();
    expect(await templateIds(), ['from-the-server']);
  });

  test('a library the server also lacks gets the starting template, safe for '
      'older builds and without cardio', () async {
    final seeded = repository.watchTemplates().firstWhere(
      (templates) => templates.isNotEmpty,
    );
    firstSync.complete();
    final WorkoutTemplate start = (await seeded).single;

    expect(start.id, 'seed-template-full-gym-session-0001');
    expect(start.name, isNot(contains('Zone 2')));
    expect(
      start.blocks.map((block) => block.type.name),
      unorderedEquals(['warmup', 'strength']),
    );
    for (final row in await database.getAll(
      'SELECT planned_sets FROM workout_block_exercises',
    )) {
      final plannedSets = jsonDecode(row['planned_sets'] as String) as List;
      expect(plannedSets, isNotEmpty);
      expect(
        plannedSets,
        everyElement(
          predicate<Object?>((set) => (set! as Map).containsKey('weightKg')),
        ),
      );
    }
    final List<String> names = await repository.fetchExerciseNames();
    expect(
      names,
      containsAll(['Barbell Back Squat', 'Barbell Romanian Deadlift']),
    );
    expect(names.where((name) => name.startsWith('Leg ')), isEmpty);
  });

  test('a blank request writes nothing', () async {
    await repository.saveTemplate(template('library'));

    await expectLater(build('built', request: '  \n'), throwsArgumentError);
    await expectLater(
      repository.chooseTodaysWorkout('library', request: ' '),
      throwsArgumentError,
    );

    expect(await templateIds(), ['library']);
    expect(await repository.fetchTodaysWorkout(), isNull);
  });

  test('today carries the request and reason', () async {
    await build('built', request: ' short, at home ');
    final today = (await repository.fetchTodaysWorkout())!;
    expect(today.templateId, 'built');
    expect(today.request, 'short, at home');
    expect(today.reason, 'Because.');
    final stored = (await repository.fetchTemplates()).single;
    expect(stored.request, 'short, at home');
  });

  test('new words delete the unstarted session they replace', () async {
    await build('first');
    await build('second');
    expect(await templateIds(), ['second']);
    expect(await rowCount('workout_blocks'), 1);
    expect(await rowCount('workout_block_exercises'), 1);

    await repository.saveTemplate(template('library'));
    await repository.chooseTodaysWorkout('library', request: 'the usual');
    expect(await templateIds(), ['library']);
  });

  test('a started session, a library template and an earlier day are all '
      'kept', () async {
    await build('started');
    await startSession('session', 'started');
    await build('next');
    expect(await templateIds(), ['next', 'started']);

    await repository.saveTemplate(template('library'));
    await repository.chooseTodaysWorkout('library', request: 'the usual');
    await build('after-library');
    expect(await templateIds(), ['after-library', 'library', 'started']);

    await database.execute("UPDATE todays_workout SET day = '2000-01-01'");
    await build('today');
    expect(await templateIds(), contains('after-library'));

    await build('today', request: 'same template, new words');
    expect(await templateIds(), contains('today'));
  });

  test('a built session cannot take over a library template', () async {
    await repository.saveTemplate(template('library'));
    await expectLater(build('library'), throwsArgumentError);
    expect((await repository.fetchTemplates()).single.request, isNull);
  });

  test('editing a built session keeps it out of the library', () async {
    await build('built');
    await repository.saveTemplate(template('built'));
    expect((await repository.fetchTemplates()).single.isFromRequest, isTrue);
  });

  test('kind and care areas survive a save that does not know them', () async {
    await repository.saveTemplate(
      template('one', kind: 'heavyClub', looksAfter: ['shoulders']),
    );
    await repository.saveTemplate(template('one'));
    await repository.saveTemplate(template('two'), keepLibraryExercises: true);

    for (final stored in await repository.fetchTemplates()) {
      final exercise = stored.blocks.single.exercises.single;
      expect(exercise.trainingKind, TrainingKind.heavyClub);
      expect(exercise.looksAfter, [CareArea.shoulders]);
    }
    final library = (await repository.fetchExercises()).single;
    expect(library.trainingKind, TrainingKind.heavyClub);
    expect(library.looksAfter, [CareArea.shoulders]);

    await startSession('session', 'one');
    await database.execute(
      'INSERT INTO session_blocks (id, session_id, block_index, type, '
      "target_duration_seconds) VALUES ('block', 'session', 0, 'strength', 60)",
    );
    await database.execute(
      'INSERT INTO session_block_exercises (id, block_id, exercise_id, '
      "exercise_index, prescription) VALUES ('link', 'block', ?, 0, '1 x 5')",
      [library.id],
    );
    final session = await SessionHydrator(database).fetchSessionById('session');
    final performed = session.blocks.single.exercises.single;
    expect(performed.trainingKind, TrainingKind.heavyClub);
    expect(performed.looksAfter, [CareArea.shoulders]);

    final encoded = WorkoutTemplateSpec.encode(
      (await repository.fetchTemplates()).first,
    );
    final reread = WorkoutTemplateSpec.decode(encoded, templateId: 'copy');
    expect(
      reread.blocks.single.exercises.single.trainingKind,
      TrainingKind.heavyClub,
    );
  });

  // The uploader sends inserts before deletes, so a rewritten row under a new
  // id would collide with the old one on the server and leave it empty.
  test('saving again writes each row back under the id it had', () async {
    Future<List<Object?>> rowIds() async => [
      for (final table in ['workout_blocks', 'workout_block_exercises'])
        for (final row in await database.getAll('SELECT id FROM $table'))
          row['id'],
    ];
    await repository.saveTemplate(template('one'));
    // As a row that synced from another build: not the id this app makes.
    await database.execute("UPDATE workout_blocks SET id = 'stored-block'");
    await database.execute(
      "UPDATE workout_block_exercises SET id = 'stored-row', "
      "block_id = 'stored-block'",
    );

    await repository.saveTemplate(template('one'));
    expect(await rowIds(), ['stored-block', 'stored-row']);

    await repository.saveTemplate(template('one', exerciseName: 'Row'));
    expect(await rowIds(), ['stored-block', isNot('stored-row')]);
  });

  test('the agent API refuses to set today without a request', () async {
    await repository.saveTemplate(template('library'));
    final container = ProviderContainer.test(
      overrides: [
        templateRepositoryPowerSyncProvider.overrideWithValue(repository),
      ],
    );
    final router = Router();
    AgentApiTemplateRoutes(container: container).mount(router);

    for (final body in [
      {'templateId': 'library'},
      {'templateId': 'library', 'request': '   '},
    ]) {
      await expectLater(
        router.call(
          Request(
            'PUT',
            Uri.parse('http://localhost/today'),
            body: jsonEncode(body),
          ),
        ),
        throwsArgumentError,
      );
    }
    expect(await repository.fetchTodaysWorkout(), isNull);
  });
}

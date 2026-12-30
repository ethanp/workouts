import 'dart:async';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/workout_generation/chosen_place_store.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_workout_prompt.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/today/draft_review_provider.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

import '../support/made_up_people.dart';
import 'today_fixtures.dart';

WorkoutExercise _exercise(String name, {String cue = 'Stay tall'}) =>
    WorkoutExercise(
      id: name,
      name: name,
      modality: ExerciseModality.mobility,
      prescription: '2 x 8',
      targetSets: 2,
      cues: [cue],
      restDuration: const Duration(seconds: 30),
      plannedSets: List.filled(2, const PlannedSet(reps: 8)),
    );

WorkoutTemplate _template(String id, {String? request}) => WorkoutTemplate(
  id: id,
  name: 'Neck mobility',
  goal: 'Mobility',
  request: request,
  blocks: [
    WorkoutBlock(
      id: '$id-block',
      type: WorkoutBlockType.warmup,
      title: 'Mobility',
      targetDuration: const Duration(minutes: 10),
      exercises: [
        _exercise('Chin Retractions'),
        _exercise('Shoulder Circles'),
        _exercise('Box Breathing'),
      ],
    ),
  ],
);

Map<String, Object?> _replace(int row, String name) => {
  'action': 'replace',
  'row': row,
  'exercise': proposedExercise(name),
};

class _ActiveSession(final Session? session) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => session;
}

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late TemplateRepositoryPowerSync repository;
  late FakeCoach coach;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    emptySnapshot = await Directory.systemTemp.createTemp('draft_review_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    repository = TemplateRepositoryPowerSync(
      database,
      waitForFirstSync: () => Completer<void>().future,
    );
    coach = FakeCoach();
    container = ProviderContainer(
      overrides: [
        trainingHistoryProvider.overrideWith(
          (ref) async => MadeUpPerson.d().history,
        ),
        backgroundNotesStreamProvider.overrideWith((ref) => Stream.value([])),
        activeInfluencesProvider.overrideWith((ref) => Stream.value([])),
        locationsProvider.overrideWith(
          (ref) => Stream.value(const [
            TrainingLocation(id: 'home', name: 'Home', equipment: 'mat'),
            TrainingLocation(
              id: 'gym',
              name: 'Gym',
              equipment: 'barbell, rack',
            ),
          ]),
        ),
        activeSessionProvider.overrideWith(() => _ActiveSession(null)),
        templateRepositoryPowerSyncProvider.overrideWithValue(repository),
        llmServiceProvider.overrideWithValue(coach),
      ],
    );
    await container.read(activeSessionProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  DraftReviewNotifier review() => container.read(draftReviewProvider.notifier);
  DraftReview state() => container.read(draftReviewProvider);

  Future<void> requestBuilt() => repository.createTodaysWorkout(
    template: _template('built', request: '10 mins neck mobility'),
    request: '10 mins neck mobility',
    reason: 'You asked for neck work.',
  );

  /// Today's plan as the app would load it again.
  Future<WorkoutTemplate> stored() async {
    final reference = (await repository.fetchTodaysWorkout())!;
    return (await repository.fetchTemplates()).singleWhere(
      (template) => template.id == reference.templateId,
    );
  }

  Future<List<WorkoutExercise>> rows() async =>
      (await stored()).blocks.expand((block) => block.exercises).toList();

  Future<List<String>> names() async =>
      (await rows()).map((exercise) => exercise.name).toList();

  test('a word change leaves every other exercise exactly as it was', () async {
    await requestBuilt();
    final before = await rows();
    coach.edits = [
      _replace(2, 'Thoracic Rotation'),
      {
        'action': 'adjust',
        'row': 1,
        'changes': {'reps': 8},
      },
    ];
    expect(await review().rewrite('thoracic rotation for circles'), isTrue);

    final after = await rows();
    expect(await names(), [
      'Chin Retractions',
      'Thoracic Rotation',
      'Box Breathing',
    ]);
    expect(after[0].toJson(), before[0].toJson());
    expect(after[2].toJson(), before[2].toJson());
    expect(state().marks, {const DraftPosition(0, 1): DraftMark.changed});
    expect(
      coach.revisions.single.request.words,
      'thoracic rotation for circles',
    );
  });

  test('hand edits persist, and undo steps back through them', () async {
    await requestBuilt();
    final original = await stored();
    await review().setNumbers(
      const DraftPosition(0, 0),
      'Chin Retractions',
      const ExerciseNumbers(sets: 3, reps: 5, restSeconds: 10),
    );
    await review().move(const DraftPosition(0, 2), 'Box Breathing', up: true);
    await review().remove(const DraftPosition(0, 2), 'Shoulder Circles');
    await review().add(0, _exercise('Bird Dog'));

    expect(await names(), ['Chin Retractions', 'Box Breathing', 'Bird Dog']);
    expect((await rows()).first.plan, '3 x 5 · rest 10 s');
    expect((await stored()).id, 'built');

    for (var step = 0; step < 4; step++) {
      expect(state().canUndo, isTrue);
      await review().undo();
    }
    expect(state().canUndo, isFalse);
    expect(
      (await stored()).blocks.single.exercises,
      original.blocks.single.exercises,
    );
  });

  test('two quick edits both land, and a stale one does not', () async {
    await requestBuilt();
    final first = review().remove(
      const DraftPosition(0, 0),
      'Chin Retractions',
    );
    // Aimed at the row that was there before the removal.
    final stale = review().remove(
      const DraftPosition(0, 0),
      'Chin Retractions',
    );
    final second = review().remove(const DraftPosition(0, 1), 'Box Breathing');
    await Future.wait([first, stale, second]);

    expect(await names(), ['Shoulder Circles']);
  });

  test('editing a saved workout changes a copy, never the library', () async {
    await repository.saveTemplate(_template('saved'));
    final library = (await repository.fetchTemplates()).single;
    await repository.chooseTodaysWorkout(
      'saved',
      request: 'neck work',
      reason: 'Your saved neck routine.',
    );

    await review().remove(const DraftPosition(0, 1), 'Shoulder Circles');
    await review().setNumbers(
      const DraftPosition(0, 0),
      'Chin Retractions',
      const ExerciseNumbers(sets: 4, reps: 6, restSeconds: 30),
    );

    final copy = await stored();
    expect(copy.id, isNot('saved'));
    expect(copy.id, isNot(startsWith('seed-template-')));
    expect(copy.request, 'neck work');
    expect(await repository.fetchTemplates(), hasLength(2));
    Future<WorkoutTemplate> saved() async => (await repository.fetchTemplates())
        .singleWhere((template) => template.id == 'saved');
    expect((await saved()).blocks, library.blocks);

    await review().undo();
    await review().undo();
    expect((await stored()).id, 'saved');
    expect((await saved()).blocks, library.blocks);
    expect(await repository.fetchTemplates(), hasLength(1));
  });

  test('an empty change asks nothing', () async {
    await requestBuilt();
    expect(await review().rewrite('  \n'), isFalse);
    expect(coach.revisions, isEmpty);
  });

  test('hand edits wait out an update, and cancel discards it', () async {
    await requestBuilt();
    coach
      ..hold = Completer<void>()
      ..edits = [_replace(2, 'Thoracic Rotation')];
    final update = review().rewrite('swap the circles');
    await pumpEventQueue();
    expect(state().isUpdating, isTrue);
    await review().remove(const DraftPosition(0, 0), 'Chin Retractions');
    review().cancelUpdate();
    coach.hold!.complete();

    expect(await update, isFalse);
    expect(state().isUpdating, isFalse);
    expect(await names(), [
      'Chin Retractions',
      'Shoulder Circles',
      'Box Breathing',
    ]);
  });

  test(
    'changes show as they arrive, and nothing is saved until all have',
    () async {
      await requestBuilt();
      coach
        ..holdAfterFirstEdit = Completer<void>()
        ..edits = [
          {'action': 'remove', 'row': 1},
          _replace(3, 'Thoracic Rotation'),
        ];
      final captions = <String>[];
      container.listen(draftReviewProvider, (_, review) {
        if (review.update case final update?
            when captions.lastOrNull != update.caption) {
          captions.add(update.caption);
        }
      });
      final change = review().rewrite('no chin retractions');
      while (state().update?.preview == null) {
        await pumpEventQueue();
      }
      final SessionDraft preview = state().update!.preview!;
      expect(
        preview.template.blocks.single.exercises.map(
          (exercise) => exercise.name,
        ),
        ['Shoulder Circles', 'Box Breathing'],
      );
      expect(await names(), hasLength(3));

      coach.holdAfterFirstEdit!.complete();
      expect(await change, isTrue);
      expect(await names(), ['Shoulder Circles', 'Thoracic Rotation']);
      expect(captions, [
        'Reading your request',
        '1 change so far',
        '2 changes so far',
        'Checking the new plan',
      ]);
    },
  );

  test('cancelling halfway keeps the plan and the marks it had', () async {
    await requestBuilt();
    coach.edits = [_replace(2, 'Thoracic Rotation')];
    await review().rewrite('swap the circles');
    final Map<DraftPosition, DraftMark> marks = state().marks;
    final before = await stored();

    coach
      ..holdAfterFirstEdit = Completer<void>()
      ..edits = [
        {'action': 'remove', 'row': 1},
        {'action': 'remove', 'row': 2},
      ];
    final change = review().rewrite('much shorter');
    while (state().update?.preview == null) {
      await pumpEventQueue();
    }
    review().cancelUpdate();
    coach.holdAfterFirstEdit!.complete();

    expect(await change, isFalse);
    expect(state().isUpdating, isFalse);
    expect(state().failure, isNull);
    expect(state().marks, marks);
    expect(state().canUndo, isTrue);
    expect(await stored(), before);
  });

  test('a failed change to one exercise names it for another try', () async {
    await requestBuilt();
    coach.failure = const SocketException('offline');
    await review().rewriteExercise(const DraftPosition(0, 1), 'make it easier');
    expect(state().failure?.words, 'Shoulder Circles: make it easier');
    review().dismissFailure();
    expect(state().failure, isNull);
  });

  test('a change to one exercise cannot reach another', () async {
    await requestBuilt();
    coach.edits = [
      _replace(1, 'Thoracic Rotation'),
      {'action': 'remove', 'row': 3},
    ];
    await review().rewriteExercise(const DraftPosition(0, 1), 'something else');

    expect(coach.revisedDrafts.single.blocks.single.exercises, hasLength(1));
    expect(await names(), [
      'Chin Retractions',
      'Thoracic Rotation',
      'Box Breathing',
    ]);
  });

  test('nothing is saved once the session has started', () async {
    await requestBuilt();
    await database.execute(
      'INSERT INTO sessions (id, template_id) VALUES (?, ?)',
      ['made-up-session', 'built'],
    );
    await review().remove(const DraftPosition(0, 0), 'Chin Retractions');
    expect(await names(), hasLength(3));
    expect(state().canUndo, isFalse);
  });

  final addsABarbell = [
    {
      'action': 'add',
      'afterRow': 3,
      'exercise': proposedExercise('Barbell Row', kind: 'gymStrength'),
    },
    _replace(2, 'Thoracic Rotation'),
  ];

  test('a tapped place still holds for a later change', () async {
    await requestBuilt();
    await const ChosenPlaceStore().remember(
      const SessionRequest(
        words: '10 mins neck mobility',
        location: TrainingLocation(id: 'home', name: 'Home', equipment: 'mat'),
      ),
    );
    coach.edits = addsABarbell;
    await review().rewrite('add something for my back');

    expect(coach.revisions.single.places.single.id, 'home');
    expect(await names(), isNot(contains('Barbell Row')));
  });

  test('a place named in the change wins over the tapped one', () async {
    await requestBuilt();
    coach.edits = addsABarbell;
    await review().rewrite('add some gym work for my back');

    expect(coach.revisions.single.places.single.id, 'gym');
    expect(await names(), contains('Barbell Row'));
  });

  test(
    'with no known place the coach is told to stay with the draft',
    () async {
      await requestBuilt();
      coach.edits = [_replace(2, 'Thoracic Rotation')];
      await review().rewrite('swap the circles');

      expect(coach.revisions.single.places, isEmpty);
      expect(
        const LlmWorkoutPromptBuilder().buildRevisionPrompt(
          coach.revisions.single,
          coach.revisedDrafts.single,
        ),
        contains('Use only equipment the draft already uses'),
      );
    },
  );

  test('an unusable reply offers a report that says why', () async {
    await requestBuilt();
    coach.edits = [
      {'action': 'remove', 'row': 9},
    ];
    final reported = errorBus.stream.first;
    expect(await review().rewrite('at the gym, less of it'), isFalse);

    expect(state().failure?.message, 'The coach could not make that change.');
    expect(
      (await reported).message,
      'Coach change: The change named row 9, but the plan has 3 rows.',
    );
  });

  test('a reply that cannot be used is asked for once more', () async {
    await requestBuilt();
    coach.edits = [
      {'action': 'remove', 'row': 9},
    ];
    coach.editsOnceTold = [_replace(2, 'Thoracic Rotation')];
    expect(await review().rewrite('less of the circles'), isTrue);

    expect(await names(), contains('Thoracic Rotation'));
    expect(coach.rejections, [
      null,
      'The change named row 9, but the plan has 3 rows.',
    ]);
  });

  test('a new focus brings its own title and reason, undone with it', () async {
    await requestBuilt();
    coach.edits = [
      _replace(2, 'Cloud Hands'),
      {'action': 'blockTitle', 'row': 2, 'title': 'Balance'},
      {
        'action': 'session',
        'title': 'Easy balance',
        'reason': 'You asked for more balance.',
      },
    ];
    expect(await review().rewrite('more balance'), isTrue);

    final after = await stored();
    expect(after.name, 'Easy balance');
    expect(after.blocks.single.title, 'Balance');
    expect(
      (await repository.fetchTodaysWorkout())!.reason,
      'You asked for more balance.',
    );

    await review().undo();
    expect((await stored()).name, 'Neck mobility');
    expect(
      (await repository.fetchTodaysWorkout())!.reason,
      'You asked for neck work.',
    );
  });

  test('a change that fails or cannot all be read keeps the draft', () async {
    await requestBuilt();
    final before = await stored();
    coach.edits = [
      {'action': 'remove', 'row': 1},
      {
        'action': 'adjust',
        'row': 2,
        'changes': {'tempo': 3},
      },
    ];
    expect(await review().rewrite('two changes'), isFalse);
    expect(await stored(), before);

    coach.failure = const SocketException('offline');
    expect(await review().rewrite('make it shorter'), isFalse);
    expect(state().failure?.message, startsWith('Could not reach the server.'));
    expect(state().failure?.words, 'make it shorter');
    expect(state().isUpdating, isFalse);
    expect(await stored(), before);
  });
}

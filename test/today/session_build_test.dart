import 'dart:async';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/llm/llm_workout_prompt.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

import '../support/made_up_people.dart';
import 'today_fixtures.dart';

const _home = TrainingLocation(
  id: 'home',
  name: 'Home',
  equipment: 'kettlebells 12, 16, 24 kg, clubs 10 lb, mat',
);

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late TemplateRepositoryPowerSync repository;
  late FakeCoach coach;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    emptySnapshot = await Directory.systemTemp.createTemp('session_build_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    repository = TemplateRepositoryPowerSync(
      database,
      waitForFirstSync: () => Completer<void>().future,
    );
    coach = FakeCoach();
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  ProviderContainer containerFor(MadeUpPerson person) {
    final container = ProviderContainer(
      overrides: [
        trainingHistoryProvider.overrideWith((ref) async => person.history),
        backgroundNotesStreamProvider.overrideWith((ref) => Stream.value([])),
        activeInfluencesProvider.overrideWith((ref) => Stream.value([])),
        locationsProvider.overrideWith((ref) => Stream.value([_home])),
        templateRepositoryPowerSyncProvider.overrideWithValue(repository),
        llmServiceProvider.overrideWithValue(coach),
        runPlanProvider.overrideWith(
          (ref) async => const RunAnotherDay(reason: 'Made-up run reason.'),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<SessionBuild> submit(ProviderContainer container, String words) async {
    await container
        .read(sessionBuildProvider.notifier)
        .submit(SessionRequest(words: words));
    return container.read(sessionBuildProvider);
  }

  Future<void> expectNothingStored() async {
    expect(await repository.fetchTodaysWorkout(), isNull);
    expect(await repository.fetchTemplates(), isEmpty);
  }

  test('there is no workout until a request is submitted', () async {
    final container = containerFor(MadeUpPerson.a());
    await expectNothingStored();

    for (final blank in ['', '   ', '\n\t ']) {
      await submit(container, blank);
    }
    expect(coach.received, isEmpty);
    await expectNothingStored();

    final built = await submit(container, 'something short at home');
    expect(built, isA<SessionBuildIdle>());
    final today = (await repository.fetchTodaysWorkout())!;
    expect(today.request, 'something short at home');
    expect(today.reason, 'You asked for something short.');
    expect((await repository.fetchTemplates()).single.id, today.templateId);
  });

  test(
    'D: an open request sends a home kind first and gets a plain reason',
    () async {
      coach.reply = proposedSession(reason: '  ');
      await submit(containerFor(MadeUpPerson.d()), 'whatever is good');

      final context = coach.received.single;
      expect(context.dueKinds.first, TrainingKind.kettlebellFunctional);
      final prompt = const LlmWorkoutPromptBuilder().buildUserPrompt(context);
      final mostDue = prompt.substring(prompt.indexOf('## Most due'));
      expect(mostDue.split('\n')[1], startsWith('- kettlebellFunctional'));
      expect(
        (await repository.fetchTodaysWorkout())!.reason,
        'You asked: "whatever is good". Your core and balance are due some '
        'kettlebell work.',
      );
    },
  );

  test('the place and a stated time filter what is due', () async {
    await submit(containerFor(MadeUpPerson.d()), '20 minutes at home');

    final context = coach.received.single;
    expect(context.places, [_home]);
    expect(context.dueKinds, isNot(contains(TrainingKind.gymStrength)));
  });

  test('a session that moves from home to the gym has both places', () {
    const commercialGym = TrainingLocation(
      id: 'eos',
      name: 'Eos Fitness',
      equipment: 'Commercial gym with barbells, machines and cables',
    );
    const dumbbellHome = TrainingLocation(
      id: 'home',
      name: 'Home',
      equipment: 'kettlebells 16 kg, dumbbells 5lb, mat',
    );
    WorkoutContext asked(String words, {TrainingLocation? tapped}) =>
        WorkoutContext(
          request: SessionRequest(words: words, location: tapped),
          history: MadeUpPerson.d().history,
          locations: const [commercialGym, dumbbellHome],
        );
    const words =
        'A bit at home, then go to the gym, and finish with about 10 minutes '
        'on the elliptical';

    for (final tapped in [null, dumbbellHome]) {
      final context = asked(words, tapped: tapped);
      expect(context.places, unorderedEquals([commercialGym, dumbbellHome]));
      expect(context.statedMinutes, isNull);
      expect(context.dueKinds, contains(TrainingKind.gymStrength));
      expect(
        const LlmWorkoutPromptBuilder().buildUserPrompt(context),
        contains('Give every place its own blocks'),
      );
    }
    expect(asked('gym, please').places, [commercialGym]);
    expect(asked('then the gym', tapped: dumbbellHome).places, hasLength(2));
    expect(asked('at home', tapped: commercialGym).places, [commercialGym]);
    expect(asked('20 minutes, then a 10 min run').statedMinutes, 20);
    expect(asked('elliptical after, 30 min of lifting').statedMinutes, 30);
  });

  test('C gets a reduced restart and nothing mentions failing', () async {
    coach.reply = proposedSession(reason: '');
    await submit(containerFor(MadeUpPerson.c()), 'ease me back in');

    final prompt = const LlmWorkoutPromptBuilder().buildUserPrompt(
      coach.received.single,
    );
    expect(prompt, contains('A gentle restart: reduced volume and load.'));
    expect(prompt, contains('Back Squat'));
    expect(prompt, contains('Start back at'));
    final reason = (await repository.fetchTodaysWorkout())!.reason;
    expect(reason, contains('starts lighter'));
    expect(reason.toLowerCase(), isNot(matches('fail|miss|behind|lapse')));
  });

  test('a sore ankle rules out jumping, running and hard balance', () async {
    coach.reply = proposedSession(
      blocks: [
        proposedBlock('Power', [
          proposedExercise('Box Jump'),
          proposedExercise('Golden Rooster Stand'),
          proposedExercise('Kettlebell Single-Leg Romanian Deadlift'),
          proposedExercise('Single-Leg Glute Bridge'),
          proposedExercise('Kettlebell Deadlift'),
        ]),
      ],
    );
    final person = MadeUpPerson.withSoreAnkle();
    await submit(containerFor(person), 'jumps please');

    expect(
      const LlmWorkoutPromptBuilder().buildUserPrompt(coach.received.single),
      contains(
        'Sore left outer ankle (3/10): no jumping, no running, no hard '
        'balance on it.',
      ),
    );
    final stored = (await repository.fetchTemplates()).single;
    expect(stored.blocks.single.exercises.map((exercise) => exercise.name), [
      'Single-Leg Glute Bridge',
      'Kettlebell Deadlift',
    ]);
  });

  test('cardio, Zone 2, its cooldown and sauna are dropped', () async {
    coach.reply = proposedSession(
      blocks: [
        proposedBlock('Strength', [proposedExercise('Kettlebell Deadlift')]),
        proposedBlock('Zone 2 finisher', [proposedExercise('Easy spin')]),
        proposedBlock('Post-cardio cooldown', [
          proposedExercise('Calf stretch'),
        ], type: 'cooldown'),
        proposedBlock('Recover', [proposedExercise('Sauna')], type: 'cooldown'),
        proposedBlock('Finisher', [
          proposedExercise('Treadmill incline walk'),
          proposedExercise('Kettlebell Suitcase Carry'),
        ]),
      ],
    );
    await submit(containerFor(MadeUpPerson.a()), 'a bit of everything');

    final stored = (await repository.fetchTemplates()).single;
    expect(stored.blocks.map((block) => block.title), ['Strength', 'Finisher']);
    expect(
      stored.blocks.last.exercises.single.name,
      'Kettlebell Suitcase Carry',
    );
  });

  test('a failed build keeps the words and stores nothing', () async {
    coach.failure = const SocketException('offline');
    final container = containerFor(MadeUpPerson.a());

    final failed = await submit(container, 'legs, gently');

    failed as SessionBuildFailed;
    expect(failed.request.words, 'legs, gently');
    expect(failed.message, 'Could not reach the server. You may be offline.');
    await expectNothingStored();
  });

  test('a reply with nothing left to do fails and stores nothing', () async {
    coach.reply = proposedSession(
      blocks: [
        proposedBlock('Cardio', [proposedExercise('Run')]),
      ],
    );

    final failed = await submit(containerFor(MadeUpPerson.a()), 'run');

    expect(failed, isA<SessionBuildFailed>());
    await expectNothingStored();
  });

  test('a cancelled build stores nothing', () async {
    final container = containerFor(MadeUpPerson.a());
    final notifier = container.read(sessionBuildProvider.notifier);

    final building = notifier.submit(const SessionRequest(words: 'legs'));
    notifier.cancel();
    await building;

    expect(container.read(sessionBuildProvider), isA<SessionBuildIdle>());
    await expectNothingStored();
  });

  test('rewording replaces the unstarted session', () async {
    final container = containerFor(MadeUpPerson.a());
    await submit(container, 'legs');
    await submit(container, 'shoulders instead');

    final today = (await repository.fetchTodaysWorkout())!;
    expect(today.request, 'shoulders instead');
    expect((await repository.fetchTemplates()).single.id, today.templateId);
  });

  test('an exercise already in the library keeps its setup and name', () async {
    final container = containerFor(MadeUpPerson.a());
    await submit(container, 'legs');
    coach.reply = proposedSession(
      blocks: [
        proposedBlock('Again', [proposedExercise('kettlebell deadlift')]),
      ],
    );
    await submit(container, 'again');

    expect(
      (await repository.fetchExercises()).map((exercise) => exercise.name),
      ['Kettlebell Deadlift'],
    );
  });

  group('a saved workout', () {
    Future<WorkoutTemplate> save(
      String name, {
      String exercise = 'Plank',
    }) async {
      final template = WorkoutTemplate(
        id: 'made-up-saved-$name',
        name: name,
        goal: 'Strength',
        blocks: [
          WorkoutBlock(
            id: 'block-$name',
            type: WorkoutBlockType.strength,
            title: 'Main',
            targetDuration: const Duration(minutes: 30),
            exercises: [
              MadeUpPerson.weightedExercise(
                name: exercise,
                weight: const Weight.kilograms(10),
              ),
            ],
          ),
        ],
      );
      await repository.saveTemplate(template);
      return (await repository.fetchTemplates()).firstWhere(
        (stored) => stored.id == template.id,
      );
    }

    test('named in the request becomes today, untouched', () async {
      final saved = await save('Full gym session');
      coach.reply = {'savedWorkout': 'full gym session', 'reason': ''};

      await submit(containerFor(MadeUpPerson.a()), 'the full gym session');

      final today = (await repository.fetchTodaysWorkout())!;
      expect(today.templateId, saved.id);
      expect(today.request, 'the full gym session');
      expect(today.reason, 'You asked: "the full gym session".');
      expect(await repository.fetchTemplates(), [saved]);
    });

    test('with an unknown name is never replaced by another one', () async {
      await save('Full gym session');
      coach.reply = {'savedWorkout': 'Mobility'};

      final failed = await submit(containerFor(MadeUpPerson.a()), 'mobility');

      expect(failed, isA<SessionBuildFailed>());
      expect(await repository.fetchTodaysWorkout(), isNull);
    });

    test('with an unknown name and blocks builds those', () async {
      await save('Full gym session');
      coach.reply = {...proposedSession(), 'savedWorkout': 'Mobility'};

      await submit(containerFor(MadeUpPerson.a()), 'mobility');

      final today = (await repository.fetchTodaysWorkout())!;
      expect(today.templateId, isNot('made-up-saved-Full gym session'));
      expect(await repository.fetchTemplates(), hasLength(2));
    });

    test('is offered to the coach, built sessions are not', () async {
      await save('Full gym session');
      await submit(containerFor(MadeUpPerson.a()), 'legs');
      await submit(containerFor(MadeUpPerson.a()), 'legs again');

      expect(coach.received.last.savedWorkouts.map((saved) => saved.name), [
        'Full gym session',
      ]);
      expect(
        const LlmWorkoutPromptBuilder().buildUserPrompt(coach.received.last),
        contains('- "Full gym session" (Strength, 30 min): Plank'),
      );
    });

    test('with jumping is not started on a sore ankle', () async {
      await save('Power day', exercise: 'Box Jump');
      coach.reply = {'savedWorkout': 'Power day'};
      final person = MadeUpPerson.withSoreAnkle();

      final failed = await submit(containerFor(person), 'power day');

      expect(failed, isA<SessionBuildFailed>());
      expect(await repository.fetchTodaysWorkout(), isNull);
    });
  });
}

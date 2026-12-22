import 'dart:async';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/services/llm/llm_errors.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/body_check_in.dart';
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

  final people = {
    'A': MadeUpPerson.a,
    'B': MadeUpPerson.b,
    'C': MadeUpPerson.c,
    'D': MadeUpPerson.d,
  };
  for (final MapEntry(key: name, value: person) in people.entries) {
    test('$name has no workout until a request is submitted', () async {
      final container = containerFor(person());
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
  }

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
    expect(context.location, _home);
    expect(context.dueKinds, isNot(contains(TrainingKind.gymStrength)));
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
    final person = MadeUpPerson(
      checkIns: [
        MadeUpPerson.checkIn(
          daysAgo: 0,
          complaints: const [
            AnkleComplaint(
              severity: ComplaintSeverity.mild,
              side: AnkleSide.left,
              part: AnklePart.outer,
            ),
          ],
        ),
      ],
    );
    await submit(containerFor(person), 'jumps please');

    expect(
      const LlmWorkoutPromptBuilder().buildUserPrompt(coach.received.single),
      contains(
        'Sore left ankle, outer (mild): no jumping, no running, no hard '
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

  /// Has done a swing at 24 kg and a bench press at 135 lb, last week.
  final loggedLifts = MadeUpPerson(
    sessions: [
      MadeUpPerson.session(
        daysAgo: 5,
        exercises: [
          MadeUpPerson.weightedExercise(
            name: 'Kettlebell Swing',
            equipment: 'Kettlebell',
            weight: const Weight.kilograms(24),
          ),
          MadeUpPerson.weightedExercise(
            name: 'Barbell Bench Press',
            weight: Weight.pounds(135),
          ),
        ],
      ),
    ],
  );

  WorkoutContext homeContext({List<WorkoutExercise> library = const []}) =>
      WorkoutContext(
        request: const SessionRequest(words: 'kettlebells at home'),
        history: loggedLifts.history,
        library: library,
        locations: [
          TrainingLocation(
            id: 'home',
            name: 'Home',
            equipment: 'Kettlebells 12, 16 kg; exercise mat',
            createdAt: DateTime(2026),
          ),
        ],
      );

  LlmWorkoutSession swings(List<PlannedSet> plannedSets) => LlmWorkoutSession(
    title: 'Swings',
    blocks: [
      LlmWorkoutBlock(
        title: 'Kettlebells',
        type: 'strength',
        estimatedMinutes: 10,
        exercises: [
          LlmExercise(
            name: 'Kettlebell Swing',
            prescription: '2 x 10 @ 24 kg',
            plannedSets: plannedSets,
          ),
        ],
      ),
    ],
  );

  test('kettlebell loads stay within what the place lists', () {
    final exercise = homeContext()
        .withinLimits(
          swings(const [
            PlannedSet(reps: 10, weight: Weight.kilograms(8)),
            PlannedSet(reps: 10, weight: Weight.kilograms(24)),
          ]),
        )
        .blocks
        .single
        .exercises
        .single;

    expect(exercise.plannedSets.map((set) => set.weight!.kilograms), [12, 16]);
    expect(exercise.prescription, '2 x 10');
  });

  test('an exercise without sets fails the build', () {
    expect(
      () => homeContext().withinLimits(swings(const [])),
      throwsA(isA<LlmException>()),
    );
  });

  test('the library offered is what the place can do, with its kinds', () {
    WorkoutExercise entry(String name, TrainingKind kind) => WorkoutExercise(
      id: name,
      name: name,
      modality: ExerciseModality.reps,
      prescription: '',
      trainingKind: kind,
    );
    final prompt = const LlmWorkoutPromptBuilder().buildUserPrompt(
      homeContext(
        library: [
          entry('Kettlebell Swing', TrainingKind.kettlebellFunctional),
          entry('Barbell Row', TrainingKind.gymStrength),
        ],
      ),
    );

    expect(prompt, contains('- Kettlebell Swing (kettlebellFunctional)'));
    expect(prompt, isNot(contains('Barbell Row')));
  });

  LlmExercise squat(List<PlannedSet> plannedSets) => LlmExercise(
    name: 'Back Squat',
    prescription: '3 x 5 @ 135 lb',
    plannedSets: plannedSets,
  );

  PlannedSet pounds(
    double load, {
    int reps = 5,
    PlannedSetType type = PlannedSetType.working,
  }) => PlannedSet(type: type, reps: reps, weight: Weight.pounds(load));

  LlmExercise builtFor(MadeUpPerson person, LlmExercise proposed) =>
      WorkoutContext(
            request: const SessionRequest(words: 'gym'),
            history: person.history,
          )
          .withinLimits(
            LlmWorkoutSession(
              title: 'Squats',
              blocks: [
                LlmWorkoutBlock(
                  title: 'Main lift',
                  type: 'strength',
                  estimatedMinutes: 20,
                  exercises: [proposed],
                ),
              ],
            ),
          )
          .blocks
          .single
          .exercises
          .single;

  PlannedLift mainLift(MadeUpPerson person, LlmExercise built) => PlannedLift(
    exerciseName: built.name,
    suggestion: person.history.liftSuggestion(
      MadeUpPerson.backSquat(pounds: 135),
    )!,
    plannedSets: built.plannedSets.where((set) => set.isWorking).toList(),
  );

  List<int> loads(LlmExercise exercise) => [
    for (final set in exercise.plannedSets) set.weight!.pounds.round(),
  ];

  test('after a long gap the session itself is lighter, warm-ups too', () {
    final person = MadeUpPerson.c();
    final built = builtFor(
      person,
      squat([
        pounds(45, type: PlannedSetType.warmup),
        pounds(125, type: PlannedSetType.warmup),
        pounds(135),
        pounds(135),
      ]),
    );

    expect(loads(built), [45, 100, 110, 110]);
    expect(built.prescription, '3 x 5');
    final shown = mainLift(person, built);
    expect(shown.comparison, 'Last time 135 lb x 5, three sets. Today 110.');
    expect(shown.why, contains('start lighter'));
  });

  test('an easy plan stays light and is not told to try more', () {
    final person = MadeUpPerson.a();
    final built = builtFor(person, squat([pounds(95, reps: 8)]));

    expect(loads(built), [95]);
    final shown = mainLift(person, built);
    expect(shown.comparison, 'Last time 135 lb x 5, three sets. Today 95 x 8.');
    expect(shown.why, isNull);
  });

  test('barbell loads are ones plates can make', () {
    final built =
        WorkoutContext(
          request: const SessionRequest(words: 'gym'),
          history: loggedLifts.history,
        ).withinLimits(
          LlmWorkoutSession(
            title: 'Bench',
            blocks: [
              LlmWorkoutBlock(
                title: 'Main lift',
                type: 'strength',
                estimatedMinutes: 20,
                exercises: [
                  LlmExercise(
                    name: 'Barbell Bench Press',
                    prescription: '2 x 5',
                    plannedSets: const [
                      PlannedSet(reps: 5, weight: Weight.kilograms(35)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );

    expect(loads(built.blocks.single.exercises.single), [75]);
  });

  test('a plan above the suggestion is capped at it', () {
    final person = MadeUpPerson.a();
    final built = builtFor(person, squat([pounds(165)]));

    expect(loads(built), [140]);
    expect(mainLift(person, built).why, 'Every rep went in last time.');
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
      final person = MadeUpPerson(
        checkIns: [
          MadeUpPerson.checkIn(
            daysAgo: 0,
            complaints: const [
              AnkleComplaint(
                severity: ComplaintSeverity.mild,
                side: AnkleSide.left,
                part: AnklePart.outer,
              ),
            ],
          ),
        ],
      );

      final failed = await submit(containerFor(person), 'power day');

      expect(failed, isA<SessionBuildFailed>());
      expect(await repository.fetchTodaysWorkout(), isNull);
    });

    test('keeps its lifts and shows what to try beside them', () {
      final person = MadeUpPerson.a();
      final today = TodayReady.withMainLifts(
        person.history,
        template: WorkoutTemplate(
          id: 'saved',
          name: 'Full gym session',
          goal: 'Strength',
          blocks: [
            WorkoutBlock(
              id: 'main',
              type: WorkoutBlockType.strength,
              title: 'Main',
              targetDuration: const Duration(minutes: 30),
              exercises: [MadeUpPerson.backSquat(pounds: 135)],
            ),
          ],
        ),
        request: 'the full gym session',
        reason: '',
        locations: const [],
      );

      expect(
        today.mainLifts.single.comparison,
        '135 lb x 5, three sets. Try 140.',
      );
    });
  });

  group('a first time', () {
    const home = TrainingLocation(
      id: 'home',
      name: 'Home',
      equipment: 'kettlebells 12, 16, 24, 32 kg, clubs 10, 15 lb',
    );

    LlmExercise built(
      String name,
      List<PlannedSet> plannedSets, {
      String words = 'whatever you think',
      MadeUpPerson? person,
    }) =>
        WorkoutContext(
              request: SessionRequest(words: words),
              history: (person ?? MadeUpPerson.d()).history,
              locations: const [home],
            )
            .withinLimits(
              LlmWorkoutSession(
                title: 'New lift',
                blocks: [
                  LlmWorkoutBlock(
                    title: 'Main',
                    type: 'strength',
                    estimatedMinutes: 20,
                    exercises: [
                      LlmExercise(
                        name: name,
                        prescription: '3 x 8',
                        plannedSets: plannedSets,
                      ),
                    ],
                  ),
                ],
              ),
            )
            .blocks
            .single
            .exercises
            .single;

    List<double> kilograms(LlmExercise exercise) => [
      for (final set in exercise.plannedSets) set.weight!.kilograms,
    ];

    const heavyBell = [PlannedSet(reps: 8, weight: Weight.kilograms(24))];

    test('starts on the lightest kettlebell or club there', () {
      expect(kilograms(built('Kettlebell Deadlift', heavyBell)), [12]);
      expect(loads(built('Club Mill', [pounds(15)])), [10]);
    });

    test('starts on the empty bar with no heavier warm-up', () {
      final bench = built('Barbell Bench Press', [
        pounds(45, type: PlannedSetType.warmup),
        pounds(75, type: PlannedSetType.warmup),
        pounds(115),
      ]);

      expect(loads(bench), [45, 45]);
    });

    test('keeps a load typed in the request', () {
      final typed = built('Kettlebell Deadlift', const [
        PlannedSet(reps: 5, weight: Weight.kilograms(32)),
      ], words: 'deadlift the 32 for 25 minutes');
      final otherLift = built(
        'Kettlebell Swing',
        heavyBell,
        words: 'deadlift the 32 and some swings',
      );

      expect(kilograms(typed), [32]);
      expect(kilograms(otherLift), [12]);
    });

    test('takes the lighter load when coming back', () {
      final afterGap = built(
        'Kettlebell Deadlift',
        const [PlannedSet(reps: 5, weight: Weight.kilograms(32))],
        words: 'deadlift the 32',
        person: MadeUpPerson.c(),
      );

      expect(kilograms(afterGap), [12]);
    });

    test('is said on the card', () {
      final today = TodayReady.withMainLifts(
        MadeUpPerson.d().history,
        template: WorkoutTemplate(
          id: 'built',
          name: 'Kettlebells',
          goal: 'Strength',
          request: 'whatever you think',
          blocks: [
            WorkoutBlock(
              id: 'main',
              type: WorkoutBlockType.strength,
              title: 'Main',
              targetDuration: const Duration(minutes: 20),
              exercises: [
                MadeUpPerson.weightedExercise(
                  name: 'Kettlebell Deadlift',
                  weight: const Weight.kilograms(16),
                ),
              ],
            ),
          ],
        ),
        request: 'whatever you think',
        reason: '',
        locations: const [home],
      );

      expect(
        today.mainLifts.single.comparison,
        'First time. Start with 16 kg.',
      );
    });
  });

  test('avoid and injury notes are hard limits, other notes are not', () {
    BackgroundNote note(NoteCategory category, String content) =>
        BackgroundNote(id: content, content: content, category: category);
    final prompt = const LlmWorkoutPromptBuilder().buildUserPrompt(
      WorkoutContext(
        request: const SessionRequest(words: 'gym'),
        history: MadeUpPerson.d().history,
        backgroundNotes: [
          note(NoteCategory.avoid, 'no behind-the-neck pressing'),
          note(NoteCategory.injuryHistory, 'made-up wrist sprain'),
          note(NoteCategory.preference, 'likes mornings'),
        ],
      ),
    );
    final limits = prompt.split('## Hard exclusions')[1].split('##').first;

    expect(limits, contains('no behind-the-neck pressing'));
    expect(limits, contains('made-up wrist sprain'));
    expect(limits, isNot(contains('likes mornings')));
  });
}

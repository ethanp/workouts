import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_workout_prompt.dart';

import '../support/made_up_people.dart';

void main() {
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

  test('the coach is told which weights an exercise has', () {
    const builder = LlmWorkoutPromptBuilder();
    final prompt = builder.buildUserPrompt(
      homeContext(
        library: const [
          WorkoutExercise(
            id: 'row',
            name: 'Made-up Cable Row',
            modality: ExerciseModality.reps,
            prescription: '',
            equipmentWeights: EquipmentWeights(
              step: WeightStep(5, WeightUnit.kilograms),
              shownIn: WeightUnit.pounds,
            ),
          ),
        ],
      ),
    );

    expect(prompt, contains('- Made-up Cable Row [weights in steps of 5 kg]'));
    for (final system in [
      builder.buildSystemPrompt(),
      builder.buildRevisionSystemPrompt(),
    ]) {
      expect(system, contains('a weight the equipment really has'));
    }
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

  LlmExercise limited(
    LlmExercise proposed, {
    MadeUpPerson? person,
    String words = 'gym',
    List<TrainingLocation> locations = const [],
  }) =>
      WorkoutContext(
            request: SessionRequest(words: words),
            history: (person ?? loggedLifts).history,
            locations: locations,
          )
          .withinLimits(
            LlmWorkoutSession(
              title: 'Lift',
              blocks: [
                LlmWorkoutBlock(
                  title: 'Main',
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
    final built = limited(
      person: person,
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
    expect(shown.comparison, 'Last time 135 lb x 5, three sets.');
    expect(shown.why, contains('start lighter'));
  });

  test('an easy plan stays light and is not told to try more', () {
    final person = MadeUpPerson.a();
    final built = limited(person: person, squat([pounds(95, reps: 8)]));

    expect(loads(built), [95]);
    final shown = mainLift(person, built);
    expect(shown.comparison, 'Last time 135 lb x 5, three sets.');
    expect(shown.why, isNull);
  });

  test('barbell loads are ones plates can make', () {
    final bench = limited(
      LlmExercise(
        name: 'Barbell Bench Press',
        prescription: '2 x 5',
        plannedSets: const [PlannedSet(reps: 5, weight: Weight.kilograms(35))],
      ),
    );

    expect(loads(bench), [75]);
  });

  test('a load the coach rounded in kilograms is one the machine has', () {
    LlmExercise press(double kilograms) => LlmExercise(
      name: 'Chest Press Machine',
      prescription: '3 x 8',
      plannedSets: [PlannedSet(reps: 8, weight: Weight.kilograms(kilograms))],
    );
    double planned(LlmExercise proposed, {String words = 'gym'}) =>
        limited(proposed, words: words).plannedSets.single.weight!.pounds;

    expect(planned(press(15.9)), closeTo(35, 0.001));
    expect(planned(press(9.1)), closeTo(20, 0.001));
    expect(planned(press(8)), closeTo(17.5, 0.001));
    expect(
      planned(press(17), words: 'chest press at 37.5'),
      closeTo(37.5, 0.3),
    );
  });

  test('a plan above the suggestion is capped at it', () {
    final person = MadeUpPerson.a();
    final built = limited(person: person, squat([pounds(165)]));

    expect(loads(built), [140]);
    expect(mainLift(person, built).why, 'Every rep went in last time.');
  });

  test('a saved workout keeps its lifts and shows what to try beside them', () {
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
    }) => limited(
      LlmExercise(name: name, prescription: '3 x 8', plannedSets: plannedSets),
      person: person ?? MadeUpPerson.d(),
      words: words,
      locations: const [home],
    );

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

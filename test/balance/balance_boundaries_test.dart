import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/lift_suggestion.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

import '../support/made_up_people.dart';

TrainingHistory historyOf(List<Session> sessions) =>
    MadeUpPerson(sessions: sessions).history;

void main() {
  test('empty history says so and suggests nothing', () {
    final history = historyOf(const []);

    for (final answer in history.answers) {
      expect(answer.verdict, AnswerVerdict.notEnoughYet, reason: answer.title);
    }
    expect(history.returnAfterGap, isNull);
    expect(history.liftSuggestion(MadeUpPerson.backSquat(pounds: 95)), isNull);
    expect(history.mix.mostDueFirst, hasLength(TrainingKind.values.length));
    expect(history.mix.mostDue(), TrainingKind.gymStrength);
    expect(history.mix.mostDue(canBeDone: (kind) => false), isNull);
    expect(history.zoneTwoPastSevenDays.minutes, 0);
    expect(history.stamina.weeks, isEmpty);
    expect(history.hasSoreAnkle, isFalse);
  });

  test('exactly 4 weeks ago belongs to the weeks before', () {
    final history = historyOf(const []);

    expect(history.isInLastFourWeeks(MadeUpPerson.daysBeforeNow(27)), isTrue);
    expect(history.isInLastFourWeeks(MadeUpPerson.daysBeforeNow(28)), isFalse);
    expect(history.isInFourWeeksBefore(MadeUpPerson.daysBeforeNow(28)), isTrue);
    expect(
      history.isInFourWeeksBefore(MadeUpPerson.daysBeforeNow(56)),
      isFalse,
    );
  });

  test('two check-ins in one window is too little', () {
    final history = MadeUpPerson(
      checkIns: [
        for (final daysAgo in [1, 2, 30, 31, 32])
          MadeUpPerson.checkIn(daysAgo: daysAgo),
      ],
    ).history;

    expect(history.comfort.verdict, AnswerVerdict.notEnoughYet);
  });

  test('3 weeks away lowers the weight and 20 days does not', () {
    final squat = MadeUpPerson.backSquat(pounds: 135);
    LiftSuggestion after(int daysAgo) => historyOf([
      MadeUpPerson.session(daysAgo: daysAgo, exercises: [squat]),
    ]).liftSuggestion(squat)!;

    expect(after(20).change, LiftChange.heavier);
    expect(after(20).suggestedWeight!.pounds, closeTo(140, 0.01));
    expect(after(21).change, LiftChange.lighter);
    expect(after(21).suggestedWeight!.pounds, closeTo(120, 0.01));
    expect(
      after(200).suggestedWeight!.pounds,
      lessThan(after(21).suggestedWeight!.pounds),
    );
    expect(
      historyOf([
        MadeUpPerson.session(daysAgo: 21, exercises: [squat]),
      ]).returnAfterGap,
      isNotNull,
    );
    expect(
      historyOf([
        MadeUpPerson.session(daysAgo: 20, exercises: [squat]),
      ]).returnAfterGap,
      isNull,
    );
  });

  test('a missed set repeats the weight', () {
    final squat = MadeUpPerson.backSquat(pounds: 45);
    final suggestion = historyOf([
      MadeUpPerson.session(daysAgo: 2, exercises: [squat], loggedSets: 2),
    ]).liftSuggestion(squat)!;

    expect(suggestion.change, LiftChange.same);
    expect(suggestion.label, '45 lb x 5, two sets. Stay at 45.');
  });

  test('every planned rep on a barbell lift adds 5 lb', () {
    final squat = MadeUpPerson.backSquat(pounds: 45);
    final suggestion = historyOf([
      MadeUpPerson.session(daysAgo: 2, exercises: [squat]),
    ]).liftSuggestion(squat)!;

    expect(suggestion.label, '45 lb x 5, three sets. Try 50.');
    expect(suggestion.lastSets, hasLength(3));
  });

  test('a warmup is never the last working weight', () {
    final squat = MadeUpPerson.backSquat(pounds: 95).copyWith(
      plannedSets: [
        PlannedSet(
          type: PlannedSetType.warmup,
          reps: 5,
          weight: Weight.pounds(135),
        ),
        PlannedSet(reps: 5, weight: Weight.pounds(95)),
      ],
    );
    final warmupOnly = historyOf([
      MadeUpPerson.session(daysAgo: 2, exercises: [squat], loggedSets: 1),
    ]);
    final both = historyOf([
      MadeUpPerson.session(daysAgo: 2, exercises: [squat]),
    ]);

    expect(warmupOnly.liftSuggestion(squat), isNull);
    expect(both.liftSuggestion(squat)!.lastWeight!.pounds, closeTo(95, 0.01));
  });

  test('a weight of zero never becomes a strength comparison', () {
    final empty = MadeUpPerson.weightedExercise(
      name: 'Empty Bar',
      weight: const Weight.kilograms(0),
    );
    final history = historyOf([
      for (final daysAgo in [1, 8, 15, 30, 37, 44])
        MadeUpPerson.session(daysAgo: daysAgo, exercises: [empty]),
    ]);

    expect(history.strength.moves, isEmpty);
    expect(history.strength.verdict, AnswerVerdict.notEnoughYet);
  });

  test('uneven reps are listed set by set', () {
    final squat = MadeUpPerson.backSquat(pounds: 45).copyWith(
      plannedSets: [
        for (final reps in [5, 5, 4])
          PlannedSet(reps: reps, weight: Weight.pounds(45)),
      ],
    );

    expect(
      historyOf([
        MadeUpPerson.session(daysAgo: 2, exercises: [squat]),
      ]).liftSuggestion(squat)!.lastTimeLabel,
      '45 lb x 5, 5, 4',
    );
  });

  test('one side short is not the whole set', () {
    final splitSquat = MadeUpPerson.weightedExercise(
      name: 'Split Squat',
      equipment: 'Barbell',
      weight: Weight.pounds(65),
      sets: 2,
      isUnilateral: true,
    );
    LiftSuggestion logging(int loggedSets) => historyOf([
      MadeUpPerson.session(
        daysAgo: 2,
        exercises: [splitSquat],
        loggedSets: loggedSets,
      ),
    ]).liftSuggestion(splitSquat)!;

    expect(logging(3).change, LiftChange.same);
    expect(
      logging(3).lastTimeLabel,
      '65 lb x 5, one set each side and one '
      'more side',
    );
    expect(logging(4).change, LiftChange.heavier);
    expect(logging(4).lastTimeLabel, '65 lb x 5, two sets each side');
  });

  test('kettlebells step only between weights that exist', () {
    final swing = MadeUpPerson.weightedExercise(
      name: 'Kettlebell Swing',
      kind: TrainingKind.kettlebellFunctional,
      weight: const Weight.kilograms(16),
    );
    const bells = [
      Weight.kilograms(12),
      Weight.kilograms(16),
      Weight.kilograms(24),
    ];
    LiftSuggestion suggest(int daysAgo, List<Weight> available) => historyOf([
      MadeUpPerson.session(daysAgo: daysAgo, exercises: [swing]),
    ]).liftSuggestion(swing, availableWeights: available)!;

    expect(suggest(2, bells).suggestedWeight, const Weight.kilograms(24));
    expect(suggest(2, const []).suggestedWeight, const Weight.kilograms(16));
    expect(suggest(30, bells).suggestedWeight, const Weight.kilograms(12));
    expect(suggest(30, const []).change, LiftChange.same);
    expect(suggest(2, bells).label, '16 kg x 5, three sets. Try 24.');
  });

  test("today's unfinished session is not last time", () {
    final history = historyOf([
      MadeUpPerson.session(
        daysAgo: 0,
        exercises: [MadeUpPerson.backSquat(pounds: 95)],
        isComplete: false,
      ),
    ]);

    expect(history.liftSuggestion(MadeUpPerson.backSquat(pounds: 95)), isNull);
  });

  test('an unlogged or kindless exercise counts toward no kind', () {
    final history = historyOf([
      MadeUpPerson.session(
        daysAgo: 1,
        exercises: [MadeUpPerson.backSquat(pounds: 95)],
        loggedSets: 0,
      ),
      MadeUpPerson.session(
        daysAgo: 2,
        exercises: [
          MadeUpPerson.weightedExercise(
            name: 'Old Cooldown',
            weight: const Weight.kilograms(1),
          ),
        ],
      ),
    ]);

    for (final attention in history.mix.mostDueFirst) {
      expect(attention.lastTrained, isNull);
    }
  });

  test('a warm-up counts only when it is the whole session', () {
    Session sessionOf(int daysAgo, TrainingKind kind, WorkoutBlockType type) {
      final session = MadeUpPerson.session(
        daysAgo: daysAgo,
        exercises: [
          MadeUpPerson.weightedExercise(
            name: kind.name,
            weight: const Weight.kilograms(1),
            kind: kind,
          ),
        ],
      );
      return session.copyWith(
        blocks: [
          for (final block in session.blocks) block.copyWith(type: type),
        ],
      );
    }

    final lifting = sessionOf(
      1,
      TrainingKind.gymStrength,
      WorkoutBlockType.strength,
    );
    final deadBugs = sessionOf(
      1,
      TrainingKind.pilatesBall,
      WorkoutBlockType.warmup,
    );
    final easyFlow = sessionOf(
      5,
      TrainingKind.chiGongMobility,
      WorkoutBlockType.warmup,
    );
    final mix = historyOf([
      lifting.copyWith(blocks: [...deadBugs.blocks, ...lifting.blocks]),
      easyFlow,
    ]).mix;

    expect(mix.of(TrainingKind.gymStrength).daysSince, 1);
    expect(mix.of(TrainingKind.pilatesBall).lastTrained, isNull);
    expect(mix.of(TrainingKind.chiGongMobility).daysSince, 5);
  });

  test('cardio without heart rate is missing, never zero', () {
    final history = MadeUpPerson(
      cardioWorkouts: [MadeUpPerson.cardio(daysAgo: 1, zoneTwoMinutes: null)],
    ).history;

    expect(history.zoneTwoPastSevenDays.minutes, isNull);
    expect(history.zoneTwoPastSevenDays.workoutsMissingHeartRate, 1);
  });

  test('the past 7 days are today and the 6 before it', () {
    final history = MadeUpPerson(
      cardioWorkouts: [
        MadeUpPerson.cardio(daysAgo: 0, zoneTwoMinutes: 10),
        MadeUpPerson.cardio(daysAgo: 6, zoneTwoMinutes: 20),
        MadeUpPerson.cardio(daysAgo: 7, zoneTwoMinutes: 40),
      ],
    ).history;

    expect(history.zoneTwoPastSevenDays.minutes, 30);
  });

  test('missing heart rate cannot make Stamina read worse', () {
    final history = MadeUpPerson(
      cardioWorkouts: [
        for (var weeksBack = 1; weeksBack <= 8; weeksBack++) ...[
          MadeUpPerson.cardio(daysAgo: 7 * weeksBack + 2, zoneTwoMinutes: 40),
          if (weeksBack <= 4)
            MadeUpPerson.cardio(
              daysAgo: 7 * weeksBack + 1,
              zoneTwoMinutes: null,
            )
          else
            MadeUpPerson.cardio(daysAgo: 7 * weeksBack + 1, zoneTwoMinutes: 40),
        ],
      ],
    ).history;

    expect(history.stamina.verdict, AnswerVerdict.notEnoughYet);
  });

  test('a week with no cardio counts as zero once cardio has started', () {
    final history = MadeUpPerson(
      cardioWorkouts: [
        for (var weeksBack = 4; weeksBack <= 8; weeksBack++)
          MadeUpPerson.cardio(daysAgo: 7 * weeksBack + 2, zoneTwoMinutes: 60),
      ],
    ).history;

    expect(history.stamina.weeklyMinutesInLastFourWeeks, 15);
    expect(history.stamina.verdict, AnswerVerdict.worse);
  });

  test('running ease comes only from runs', () {
    StaminaEase easeFor(CardioType type) => StaminaEase(
      MadeUpPerson(
        cardioWorkouts: [
          for (final daysAgo in [1, 8, 15, 30, 37, 44])
            MadeUpPerson.cardio(
              daysAgo: daysAgo,
              zoneTwoMinutes: 30,
              type: type,
              metersPerHeartbeat: daysAgo < 28 ? 1.3 : 1.1,
            ),
        ],
      ).history,
    );

    expect(easeFor(CardioType.outdoorRun).verdict, AnswerVerdict.better);
    expect(easeFor(CardioType.indoorCycle).points, 0);
  });

  test('a sore ankle lasts until a check-in without one', () {
    const sore = AnkleComplaint(
      severity: ComplaintSeverity.bad,
      side: AnkleSide.right,
      part: AnklePart.front,
    );
    final stillSore = MadeUpPerson(
      checkIns: [
        MadeUpPerson.checkIn(daysAgo: 40, complaints: [sore]),
      ],
    ).history;
    final recovered = MadeUpPerson(
      checkIns: [
        MadeUpPerson.checkIn(daysAgo: 1),
        MadeUpPerson.checkIn(daysAgo: 40, complaints: [sore]),
      ],
    ).history;

    expect(stillSore.hasSoreAnkle, isTrue);
    expect(recovered.hasSoreAnkle, isFalse);
  });

  test('goal titles that could mean something else get no goal line', () {
    final squats = [
      for (final daysAgo in [1, 8])
        MadeUpPerson.session(
          daysAgo: daysAgo,
          exercises: [
            MadeUpPerson.backSquat(pounds: 135),
            MadeUpPerson.weightedExercise(
              name: 'Front Squat',
              weight: Weight.pounds(95),
            ),
          ],
        ),
    ];
    String? goalMove(String title) => MadeUpPerson(
      sessions: squats,
      goals: [
        FitnessGoal(id: 'goal', title: title, category: GoalCategory.strength),
      ],
    ).history.strength.goalProgress.firstOrNull?.moveName;

    expect(goalMove('225x5 squat set'), 'Back Squat');
    expect(goalMove('135 lb x 5 front squat'), 'Front Squat');
    expect(goalMove('3x5 squats'), isNull);
    expect(goalMove('5x5 squat'), isNull);
    expect(goalMove('225x5 bench press'), isNull);
    expect(goalMove('Squat more'), isNull);
  });

  test('improvements name only what beat last time', () {
    final before = MadeUpPerson.session(
      daysAgo: 3,
      exercises: [MadeUpPerson.backSquat(pounds: 95)],
    );
    final heavier = MadeUpPerson.session(
      daysAgo: 0,
      exercises: [MadeUpPerson.backSquat(pounds: 100)],
    );
    final same = MadeUpPerson.session(
      daysAgo: 0,
      exercises: [MadeUpPerson.backSquat(pounds: 95)],
    );

    expect(historyOf([before, heavier]).improvementsIn(heavier), [
      'Back Squat: 100 lb x 5, up from 95 lb x 5.',
    ]);
    expect(historyOf([before, same]).improvementsIn(same), isEmpty);
    expect(historyOf([same]).improvementsIn(same), isEmpty);
  });
}

class StaminaEase(final TrainingHistory history) {
  AnswerVerdict get verdict => history.stamina.runEaseVerdict;
  int get points => history.stamina.runEase.length;
}

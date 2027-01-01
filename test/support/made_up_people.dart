import 'dart:convert';

import 'package:ethan_ui/testing.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The made-up people the README describes, fully hydrated as of [now] (a
/// Wednesday noon). None of them has a today's workout.
///
/// - [MadeUpPerson.a] and [MadeUpPerson.b]: 16 gym sessions in 8 weeks and 90
///   cardio points a week. A's squat goes 95 to 135 lb and the days a week
///   with something bothering them fall from 5 to 2; B's stay at 95 lb and 5.
/// - [MadeUpPerson.c]: trained for 8 weeks, then nothing for 10.
/// - [MadeUpPerson.d]: two weeks of gym sessions only.
class MadeUpPerson({
  final List<Session> sessions = const [],
  final List<CardioWorkout> cardioWorkouts = const [],

  /// As rows of Health's `health_notes`.
  final List<Map<String, dynamic>> healthNotes = const [],
  final List<MovementSelfCheck> selfChecks = const [],
  final List<FitnessGoal> goals = const [],
}) {
  static final DateTime now = screenshotMoment;

  static const squatGoal = FitnessGoal(
    id: 'made-up-goal',
    title: '225x5 squat set',
    category: GoalCategory.strength,
  );

  HealthLog get healthLog =>
      HealthLog.fromRows(noteRows: healthNotes, conditionRows: const []);

  TrainingHistory get history => TrainingHistory(
    sessions: sessions,
    cardioWorkouts: cardioWorkouts,
    healthLog: healthLog,
    selfChecks: selfChecks,
    goals: goals,
    now: now,
  );

  factory a() => _eightSteadyWeeks(
    squatPounds: const [
      95, 95, 100, 105, 105, 110, 115, 115, //
      115, 120, 120, 125, 125, 130, 130, 135,
    ],
    complaintsByWeeksBack: const [2, 2, 2, 2, 4, 5, 5, 5],
    latestBalanceSeconds: 22,
    latestDeepSquat: MovementQuality.easy,
  );

  factory b() => _eightSteadyWeeks(
    squatPounds: List.filled(16, 95),
    complaintsByWeeksBack: List.filled(8, 5),
    latestBalanceSeconds: 14,
    latestDeepSquat: MovementQuality.almost,
  );

  factory c() => MadeUpPerson(
    sessions: [
      for (var weeksBack = 7; weeksBack >= 0; weeksBack--)
        for (final daysIntoWeek in const [3, 0])
          session(
            daysAgo: 70 + 7 * weeksBack + daysIntoWeek,
            exercises: [backSquat(pounds: 135)],
          ),
    ],
    cardioWorkouts: [
      for (var weeksBack = 7; weeksBack >= 0; weeksBack--)
        cardio(daysAgo: 71 + 7 * weeksBack, zoneTwoMinutes: 45),
    ],
    goals: const [squatGoal],
  );

  factory d() => MadeUpPerson(
    sessions: [
      for (final daysAgo in const [11, 8, 4, 1])
        session(daysAgo: daysAgo, exercises: [backSquat(pounds: 95)]),
    ],
  );

  static const soreLeftAnkle = ('Ankle', 'Left outer', 3);

  /// Nothing recorded but a mildly sore outer left ankle, today.
  factory withSoreAnkle() => MadeUpPerson(
    healthNotes: [
      healthNote(daysAgo: 0, symptoms: const [soreLeftAnkle]),
    ],
  );

  static MadeUpPerson _eightSteadyWeeks({
    required List<int> squatPounds,
    required List<int> complaintsByWeeksBack,
    required int latestBalanceSeconds,
    required MovementQuality latestDeepSquat,
  }) {
    final sessionDaysAgo = [
      for (var weeksBack = 7; weeksBack >= 0; weeksBack--)
        for (final daysIntoWeek in const [4, 1]) 7 * weeksBack + daysIntoWeek,
    ];
    return MadeUpPerson(
      sessions: [
        for (final (sessionNumber, daysAgo) in sessionDaysAgo.indexed)
          session(
            daysAgo: daysAgo,
            exercises: [backSquat(pounds: squatPounds[sessionNumber])],
          ),
      ],
      // Mondays and Fridays, so every Monday-to-Sunday week has 90.
      cardioWorkouts: [
        for (var weeksBack = 0; weeksBack <= 8; weeksBack++)
          for (final daysIntoWeek in const [2, 5])
            cardio(daysAgo: 7 * weeksBack + daysIntoWeek, zoneTwoMinutes: 45),
      ],
      healthNotes: [
        for (var weeksBack = 7; weeksBack >= 0; weeksBack--)
          for (var daysIntoWeek = 5; daysIntoWeek >= 1; daysIntoWeek--)
            healthNote(
              daysAgo: 7 * weeksBack + daysIntoWeek,
              symptoms: [
                if (daysIntoWeek > 5 - complaintsByWeeksBack[weeksBack])
                  daysIntoWeek == 3 ? soreLeftAnkle : ('Back', '', 3),
              ],
            ),
      ],
      selfChecks: [
        selfCheck(daysAgo: 35, balanceSeconds: 14),
        selfCheck(
          daysAgo: 6,
          balanceSeconds: latestBalanceSeconds,
          deepSquat: latestDeepSquat,
        ),
      ],
      goals: const [squatGoal],
    );
  }

  static DateTime daysBeforeNow(int daysAgo, {int hour = 9}) =>
      DateTime(now.year, now.month, now.day - daysAgo, hour);

  static WorkoutExercise backSquat({
    required num pounds,
    int sets = 3,
    int reps = 5,
  }) => weightedExercise(
    name: 'Back Squat',
    equipment: 'Barbell',
    kind: TrainingKind.gymStrength,
    weight: Weight.pounds(pounds.toDouble()),
    sets: sets,
    reps: reps,
  );

  static WorkoutExercise weightedExercise({
    required String name,
    String? equipment,
    TrainingKind? kind,
    required Weight weight,
    int sets = 3,
    int reps = 5,
    Sidedness sidedness = Sidedness.together,
  }) => WorkoutExercise(
    id: 'made-up-${name.toLowerCase().replaceAll(' ', '-')}',
    name: name,
    equipment: equipment,
    modality: ExerciseModality.reps,
    prescription: '$sets x $reps',
    trainingKind: kind,
    sidedness: sidedness,
    setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
    plannedSets: List.filled(sets, PlannedSet(reps: reps, weight: weight)),
  );

  /// A finished one-block session in which every planned set (each side of a
  /// one-sided one) was logged as planned, except that [loggedSets] caps how
  /// many were logged per exercise.
  static Session session({
    required int daysAgo,
    required List<WorkoutExercise> exercises,
    int? loggedSets,
    bool isComplete = true,
  }) {
    final id = 'made-up-session-$daysAgo';
    final startedAt = daysBeforeNow(daysAgo);
    final blockId = '$id-block';
    return Session(
      id: id,
      templateId: 'made-up-template',
      startedAt: startedAt,
      completedAt: isComplete
          ? startedAt.add(const Duration(minutes: 45))
          : null,
      blocks: [
        SessionBlock(
          id: blockId,
          sessionId: id,
          type: WorkoutBlockType.strength,
          blockIndex: 0,
          targetDuration: const Duration(minutes: 45),
          exercises: exercises,
          logs: [
            for (final exercise in exercises)
              for (
                var setIndex = 0;
                setIndex < (loggedSets ?? exercise.effectiveTargetSets);
                setIndex++
              )
                SessionSetLog(
                  id: '$blockId-${exercise.id}-$setIndex',
                  sessionBlockId: blockId,
                  exerciseId: exercise.id,
                  setIndex: setIndex,
                  weight: exercise.plannedSetForLogIndex(setIndex)?.weight,
                  reps: exercise.plannedSetForLogIndex(setIndex)?.reps,
                  duration: exercise.plannedSetForLogIndex(setIndex)?.duration,
                ),
          ],
        ),
      ],
    );
  }

  /// [zoneTwoMinutes] null means no heart rate was recorded.
  static CardioWorkout cardio({
    required int daysAgo,
    required int? zoneTwoMinutes,
    CardioType type = CardioType.indoorCycle,
    double? metersPerHeartbeat,
  }) {
    final startedAt = daysBeforeNow(daysAgo, hour: 7);
    final durationSeconds = (zoneTwoMinutes ?? 45) * 60;
    return CardioWorkout(
      id: 'made-up-cardio-$daysAgo',
      externalWorkoutId: 'made-up-external-$daysAgo',
      activityType: type,
      startedAt: startedAt,
      endedAt: startedAt.add(Duration(seconds: durationSeconds)),
      durationSeconds: durationSeconds,
      distanceMeters: 5000,
      zoneTime: HrZoneTime(zone2: (zoneTwoMinutes ?? 0) * 60),
      hasHrSamples: zoneTwoMinutes != null,
      metersPerHeartbeat: metersPerHeartbeat,
      routeAvailable: false,
      sourceName: 'Made-up Watch',
    );
  }

  /// A note written at 10 that morning. [symptoms] are (major, minor,
  /// severity).
  static Map<String, dynamic> healthNote({
    required int daysAgo,
    List<(String, String, int)> symptoms = const [],
  }) => {
    'date_time': daysBeforeNow(daysAgo, hour: 10).toIso8601String(),
    'symptoms_list': jsonEncode([
      for (final (major, minor, severity) in symptoms)
        {
          'major_component': major,
          'minor_component': minor,
          'severity_level': severity,
        },
    ]),
  };

  static MovementSelfCheck selfCheck({
    required int daysAgo,
    required int balanceSeconds,
    MovementQuality deepSquat = MovementQuality.almost,
  }) => MovementSelfCheck(
    id: 'made-up-self-check-$daysAgo',
    recordedAt: daysBeforeNow(daysAgo),
    leftLegBalanceSeconds: balanceSeconds,
    rightLegBalanceSeconds: balanceSeconds,
    deepSquat: deepSquat,
    leftShoulderRotation: MovementQuality.almost,
    rightShoulderRotation: MovementQuality.almost,
  );
}

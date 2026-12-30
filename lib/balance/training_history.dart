import 'package:collection/collection.dart';
import 'package:workouts/balance/comfort_answer.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/lift_suggestion.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/session_improvements.dart';
import 'package:workouts/balance/strength_answer.dart';
import 'package:workouts/balance/training_mix.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/features/history/charts/weekly_activity_aggregator.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// Everything the balancing and progress are derived from, as of [now].
///
/// Takes records in any order. Anything dated after the day of [now] is
/// ignored, and all day arithmetic is on local calendar days.
class TrainingHistory({
  required List<Session> sessions,
  List<CardioWorkout> cardioWorkouts = const [],
  List<BodyCheckIn> checkIns = const [],
  List<MovementSelfCheck> selfChecks = const [],
  final List<FreedomObservation> observations = const [],
  final List<FitnessGoal> goals = const [],
  required final DateTime now,
}) {
  /// The 4 weeks an answer looks at, and the 4 it compares them with.
  static const comparisonWindowDays = 28;

  this {
    this.sessions = sessions
        .where((session) => daysAgo(session.startedAt) >= 0)
        .sortedBy((session) => session.startedAt);
    this.cardioWorkouts = {
      for (final workout in cardioWorkouts)
        if (daysAgo(workout.startedAt) >= 0) workout.id: workout,
    }.values.sortedBy((workout) => workout.startedAt);
    this.checkIns = checkIns
        .where((checkIn) => daysAgo(checkIn.recordedAt) >= 0)
        .sortedBy((checkIn) => checkIn.recordedAt);
    this.selfChecks = selfChecks
        .where((selfCheck) => daysAgo(selfCheck.recordedAt) >= 0)
        .sortedBy((selfCheck) => selfCheck.recordedAt);
  }

  /// Oldest first, like the three lists below.
  late final List<Session> sessions;
  late final List<CardioWorkout> cardioWorkouts;
  late final List<BodyCheckIn> checkIns;
  late final List<MovementSelfCheck> selfChecks;

  /// Sessions whose logged sets are history: finished ones, and ones left open
  /// on an earlier day. Today's unfinished session is not "last time" yet.
  late final List<Session> pastSessions = sessions
      .where((session) => session.isComplete || daysAgo(session.startedAt) > 0)
      .toList();

  /// Calendar days from [moment] to [now]; 0 is today.
  int daysAgo(DateTime moment) =>
      _utcDay(now).difference(_utcDay(moment)).inDays;

  static DateTime _utcDay(DateTime moment) {
    final local = moment.toLocal();
    return DateTime.utc(local.year, local.month, local.day);
  }

  static DateTime weekStartOf(DateTime moment) =>
      WeeklyActivityAggregator.mondayOf(moment.toLocal());

  bool isInLastFourWeeks(DateTime moment) {
    final days = daysAgo(moment);
    return days >= 0 && days < comparisonWindowDays;
  }

  /// Exactly 4 weeks ago belongs here, not to the last 4 weeks.
  bool isInFourWeeksBefore(DateTime moment) {
    final days = daysAgo(moment);
    return days >= comparisonWindowDays && days < 2 * comparisonWindowDays;
  }

  /// Every time each exercise was logged with working sets, oldest first,
  /// keyed by [ExercisePerformance.exerciseKey].
  late final Map<String, List<ExercisePerformance>> performancesByExercise =
      groupBy(
        pastSessions.expand(ExercisePerformance.allIn),
        (performance) => performance.key,
      );

  /// Ankle complaints of the latest check-in. They stand until a later
  /// check-in has none.
  List<BodyComplaint> get soreAnkles =>
      checkIns.lastOrNull?.complaints
          .where((complaint) => complaint.isAnkle)
          .toList() ??
      const [];

  /// While true, leave out jumping, running and hard balance work.
  bool get hasSoreAnkle => soreAnkles.isNotEmpty;

  late final TrainingMix mix = TrainingMix.fromHistory(this);

  /// Null unless the last session with a logged set was 3 weeks or more ago.
  ReturnAfterGap? get returnAfterGap => ReturnAfterGap.fromHistory(this);

  /// Null when this exercise has never been logged.
  ///
  /// [availableWeights] are the kettlebells or clubs that exist where the
  /// session happens; barbell lifts ignore them.
  LiftSuggestion? liftSuggestion(
    WorkoutExercise exercise, {
    List<Weight> availableWeights = const [],
  }) => LiftSuggestion.fromHistory(this, exercise, availableWeights);

  late final ComfortAnswer comfort = ComfortAnswer.fromHistory(this);
  late final StrengthAnswer strength = StrengthAnswer.fromHistory(this);
  late final PhysicalFreedom freedom = PhysicalFreedom(this, observations);

  late final RunPlan runPlan = RunPlan.fromHistory(this);

  List<ProgressAnswer> get answers => [strength, comfort];

  /// Today and the 6 days before it, so a new week never starts at zero.
  CardioPointsWeek get cardioPointsPastSevenDays =>
      CardioPointsWeek.endingOn(this, now);

  /// One line for each exercise of [finished] that beat its previous time.
  /// Empty when none did.
  List<String> improvementsIn(Session finished) =>
      SessionImprovements(history: this, finished: finished).lines;
}

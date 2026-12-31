import 'package:workouts/services/repositories/freedom_repository.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:powersync/powersync.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/features/history/history_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/progress/progress_screen.dart';
import 'package:workouts/models/activity_calendar_day.dart';
import 'package:workouts/models/activity_item.dart';
import 'package:workouts/models/cardio_best_effort.dart';
import 'package:workouts/models/distance_bucket.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
import 'package:workouts/services/repositories/movement_self_checks_repository.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

/// Progress inside the app's tab bar, the way it is used.
Widget progressInTabs() => const EMainTabScreen(
  tabs: [
    EMainTab(icon: Icons.today_outlined, label: 'Today', screen: SizedBox()),
    EMainTab(icon: Icons.insights, label: 'Progress', screen: ProgressScreen()),
    EMainTab(icon: Icons.map_outlined, label: 'Program', screen: SizedBox()),
  ],
);

/// The tabs open on Today.
Future<void> openProgressTab(
  ERenderedScreen rendered,
  WidgetTester tester,
) async {
  await tester.tap(find.text('Progress'));
  await rendered.settle();
}

/// Only ever asked whether it is open.
class _OpenDatabase() extends Fake implements PowerSyncDatabase;

/// Every stream Progress reads, fed from [person] instead of a database. Pass
/// [selfChecks] or [checkIns] to keep those in a repository instead.
List<Override> recordsOf(
  MadeUpPerson person, {
  MovementSelfChecksRepository? selfChecks,
  FreedomRepository? freedom,
  BodyCheckInsRepository? checkIns,
  List<TrainingLocation> locations = const [],
  DateTime? now,
}) => [
  locationsProvider.overrideWith((ref) => Stream.value(locations)),
  powerSyncDatabaseProvider.overrideWithValue(AsyncValue.data(_OpenDatabase())),
  currentTimeProvider.overrideWithValue(() => now ?? MadeUpPerson.now),
  sessionHistoryProvider.overrideWith((ref) => Stream.value(person.sessions)),
  cardioWorkoutsProvider.overrideWith(
    (ref) => Stream.value(person.cardioWorkouts),
  ),
  if (checkIns == null)
    bodyCheckInsProvider.overrideWith(
      (ref) => Stream.value(person.checkIns.reversed.toList()),
    )
  else
    bodyCheckInsRepositoryProvider.overrideWithValue(checkIns),
  if (freedom == null)
    freedomObservationsProvider.overrideWith((ref) => Stream.value([]))
  else
    freedomRepositoryProvider.overrideWithValue(freedom),
  if (selfChecks == null)
    movementSelfChecksProvider.overrideWith(
      (ref) => Stream<List<MovementSelfCheck>>.value(
        person.selfChecks.reversed.toList(),
      ),
    )
  else
    movementSelfChecksRepositoryProvider.overrideWithValue(selfChecks),
  activeGoalsStreamProvider.overrideWith((ref) => Stream.value(person.goals)),
  activityListProvider.overrideWith((ref) => Stream.value(_activities(person))),
  activityCalendarDaysProvider.overrideWith(
    (ref) => Stream.value(_calendarDays(person)),
  ),
  cardioBestEffortsProvider.overrideWith(
    (ref) => Stream.value(_bestEfforts(person)),
  ),
  templatesMapProvider.overrideWith((ref) async => <String, WorkoutTemplate>{}),
];

List<ActivityItem> _activities(MadeUpPerson person) => [
  ...person.sessions.map(ActivitySession.new),
  ...person.cardioWorkouts.map(ActivityCardio.new),
]..sort((left, right) => right.startedAt.compareTo(left.startedAt));

List<ActivityCalendarDay> _calendarDays(MadeUpPerson person) {
  final days = <DateTime>{
    for (final activity in _activities(person))
      DateUtils.dateOnly(activity.startedAt),
  }.toList()..sort();
  return [
    for (final day in days)
      () {
        final cardio = person.cardioWorkouts.where(
          (workout) => DateUtils.isSameDay(workout.startedAt, day),
        );
        final sessions = person.sessions.where(
          (session) => DateUtils.isSameDay(session.startedAt, day),
        );
        return ActivityCalendarDay(
          date: day,
          outdoorRunDistanceMeters: cardio
              .where((workout) => workout.activityType == CardioType.outdoorRun)
              .fold(0, (sum, workout) => sum + workout.distanceMeters),
          totalCardioDurationSeconds: cardio.fold(
            0,
            (sum, workout) => sum + workout.durationSeconds,
          ),
          cardioZoneTime: cardio.fold(
            HrZoneTime.zero,
            (sum, workout) => sum + workout.zoneTime,
          ),
          cardioHasHrData: cardio.any((workout) => workout.hasHrSamples),
          cardioCount: cardio.length,
          totalSessionDurationSeconds: sessions.length * 45 * 60,
          sessionZoneTime: HrZoneTime.zero,
          sessionCount: sessions.length,
        );
      }(),
  ];
}

List<CardioBestEffort> _bestEfforts(MadeUpPerson person) => [
  for (final workout in person.cardioWorkouts)
    if (workout.activityType == CardioType.outdoorRun)
      CardioBestEffort(
        bucket: DistanceBucket.oneMile,
        elapsedSeconds: 600,
        workoutStartedAt: workout.startedAt,
        activityType: workout.activityType,
      ),
];

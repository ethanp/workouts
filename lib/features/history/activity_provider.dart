import 'package:workouts/providers/current_time_provider.dart';

import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart' show DateTimeRange;
import 'package:powersync/powersync.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/activity_calendar_day.dart';
import 'package:workouts/models/activity_item.dart';
import 'package:workouts/models/cardio_calendar_day.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/session_calendar_day.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/services/repositories/cardio_repository_powersync.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';
import 'package:workouts/services/repositories/stored_workout_route.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';
import 'package:workouts/services/repositories/vehicle_ride_removal.dart';

part 'activity_provider.g.dart';

Stream<T> _pendingStream<T>(Ref ref) {
  final streamController = StreamController<T>();
  ref.onDispose(streamController.close);
  return streamController.stream;
}

@riverpod
Stream<List<ActivityItem>> activityList(Ref ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) return _pendingStream(ref);

  final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
  final sessionRepository = SessionRepositoryPowerSync(
    powerSyncDatabase,
    ref.watch(templateRepositoryPowerSyncProvider),
  );

  List<CardioWorkout>? lastCardioWorkouts;
  List<Session>? lastSessions;
  final streamController = StreamController<List<ActivityItem>>();
  ref.onDispose(streamController.close);

  void emit() {
    if (lastCardioWorkouts != null && lastSessions != null) {
      final activityItems = <ActivityItem>[
        ...lastCardioWorkouts!.map(
          (cardioWorkout) => ActivityCardio(cardioWorkout),
        ),
        ...lastSessions!.map((session) => ActivitySession(session)),
      ];
      activityItems.sort(
        (newerActivity, olderActivity) =>
            olderActivity.startedAt.compareTo(newerActivity.startedAt),
      );
      streamController.add(activityItems);
    }
  }

  final sub1 = cardioRepository.watchCardioWorkouts().listen((cardioWorkouts) {
    lastCardioWorkouts = cardioWorkouts;
    emit();
  });
  final sub2 = sessionRepository.watchSessions().listen((sessions) {
    lastSessions = sessions;
    emit();
  });
  ref.onDispose(() {
    sub1.cancel();
    sub2.cancel();
  });

  return streamController.stream;
}

@riverpod
Stream<List<ActivityCalendarDay>> activityCalendarDays(Ref ref) {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) return _pendingStream(ref);

  final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
  final sessionRepository = SessionRepositoryPowerSync(
    powerSyncDatabase,
    ref.watch(templateRepositoryPowerSyncProvider),
  );

  List<CardioCalendarDay>? lastCardioDays;
  List<SessionCalendarDay>? lastSessionDays;
  final streamController = StreamController<List<ActivityCalendarDay>>();
  ref.onDispose(streamController.close);

  ActivityCalendarDay activityDayFromCardio(CardioCalendarDay cardioDay) =>
      ActivityCalendarDay(
        date: cardioDay.date,
        outdoorRunDistanceMeters: cardioDay.outdoorRunDistanceMeters,
        totalCardioDurationSeconds: cardioDay.totalDurationSeconds,
        cardioZoneTime: cardioDay.zoneTime,
        cardioHasHrData: cardioDay.hasHrData,
        cardioCount: cardioDay.workoutCount,
        totalSessionDurationSeconds: 0,
        sessionZoneTime: HrZoneTime.zero,
        sessionCount: 0,
      );

  ActivityCalendarDay mergeSessionInto(
    ActivityCalendarDay existingActivityDay,
    SessionCalendarDay sessionDay,
  ) => ActivityCalendarDay(
    date: existingActivityDay.date,
    outdoorRunDistanceMeters: existingActivityDay.outdoorRunDistanceMeters,
    totalCardioDurationSeconds: existingActivityDay.totalCardioDurationSeconds,
    cardioZoneTime: existingActivityDay.cardioZoneTime,
    cardioHasHrData: existingActivityDay.cardioHasHrData,
    cardioCount: existingActivityDay.cardioCount,
    totalSessionDurationSeconds: sessionDay.totalDurationSeconds,
    sessionZoneTime: sessionDay.zoneTime,
    sessionCount: sessionDay.sessionCount,
  );

  ActivityCalendarDay activityDayFromSession(SessionCalendarDay sessionDay) =>
      ActivityCalendarDay(
        date: sessionDay.date,
        outdoorRunDistanceMeters: 0,
        totalCardioDurationSeconds: 0,
        cardioZoneTime: HrZoneTime.zero,
        cardioHasHrData: false,
        cardioCount: 0,
        totalSessionDurationSeconds: sessionDay.totalDurationSeconds,
        sessionZoneTime: sessionDay.zoneTime,
        sessionCount: sessionDay.sessionCount,
      );

  void emit() {
    if (lastCardioDays != null && lastSessionDays != null) {
      final byDate = <DateTime, ActivityCalendarDay>{};
      for (final cardioDay in lastCardioDays!) {
        byDate[cardioDay.date] = activityDayFromCardio(cardioDay);
      }
      for (final sessionDay in lastSessionDays!) {
        byDate.update(
          sessionDay.date,
          (existingActivityDay) =>
              mergeSessionInto(existingActivityDay, sessionDay),
          ifAbsent: () => activityDayFromSession(sessionDay),
        );
      }
      final days = byDate.values.toList().sortedOn(
        (activityDay) => activityDay.date,
      );
      streamController.add(days);
    }
  }

  final sub1 = cardioRepository.watchCalendarDays().listen((
    cardioCalendarDays,
  ) {
    lastCardioDays = cardioCalendarDays;
    emit();
  });
  final sub2 = sessionRepository.watchSessionCalendarDays().listen((
    sessionCalendarDays,
  ) {
    lastSessionDays = sessionCalendarDays;
    emit();
  });
  ref.onDispose(() {
    sub1.cancel();
    sub2.cancel();
  });

  return streamController.stream;
}

@riverpod
DateTimeRange? chartDateRange(Ref ref) {
  final days = ref.watch(activityCalendarDaysProvider).value;
  if (days == null || days.isEmpty) return null;

  DateTime? earliest;
  for (final day in days) {
    if (!day.hasActivity) continue;
    if (earliest == null || day.date.isBefore(earliest)) earliest = day.date;
  }
  if (earliest == null) return null;

  final now = ref.watch(currentTimeProvider)();
  return DateTimeRange(start: earliest.startOfDay, end: now.startOfDay);
}

@riverpod
Future<List<ActivityItem>> activityForDate(Ref ref, DateTime date) async {
  final powerSyncDatabase = ref.watch(powerSyncDatabaseProvider).value;
  if (powerSyncDatabase == null) return [];

  final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
  final sessionRepository = SessionRepositoryPowerSync(
    powerSyncDatabase,
    ref.watch(templateRepositoryPowerSyncProvider),
  );

  final cardioWorkouts = await cardioRepository.getWorkoutsForDate(date);
  final sessions = await sessionRepository.getSessionsForDate(date);
  final activityItems = <ActivityItem>[
    ...cardioWorkouts.map((cardioWorkout) => ActivityCardio(cardioWorkout)),
    ...sessions.map((session) => ActivitySession(session)),
  ];
  activityItems.sort(
    (olderActivity, newerActivity) =>
        olderActivity.startedAt.compareTo(newerActivity.startedAt),
  );
  return activityItems;
}

@riverpod
class MetricsBackfillController() extends _$MetricsBackfillController {
  bool _disposed = false;
  Future<void>? _inFlight;

  @override
  MetricsBackfillStatus build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const MetricsBackfillStatus.idle();
  }

  /// Joins a pass already running, then runs again so workouts imported
  /// during that pass are included.
  Future<void> runBackfill({
    void Function(int done, int total)? onZoneProgress,
  }) {
    final backfillInFlight = _inFlight;
    if (backfillInFlight != null) {
      return backfillInFlight.then(
        (_) => runBackfill(onZoneProgress: onZoneProgress),
      );
    }
    final flight = _computeZones(onZoneProgress);
    _inFlight = flight;
    return flight.whenComplete(() {
      if (identical(_inFlight, flight)) _inFlight = null;
    });
  }

  Future<void> _computeZones(
    void Function(int done, int total)? onZoneProgress,
  ) async {
    final powerSyncDatabase = ref.read(powerSyncDatabaseProvider).value;
    if (powerSyncDatabase == null) return;

    final keepBackfillAlive = ref.keepAlive();
    try {
      // Before zones: a removed ride clears them so they are computed again.
      await VehicleRideRemoval(
        powerSync: powerSyncDatabase,
        healthKit: ref.read(healthKitBridgeProvider),
        storedRoute: StoredWorkoutRoute(ref.read(postgrestUrlProvider)),
      ).removeFromUncheckedWorkouts();
      final wroteZones = await _writeExpandedZoneTimes(
        powerSyncDatabase,
        onZoneProgress,
      );
      await CardioRepositoryPowerSync(powerSyncDatabase)
          .weighCardioPointsByExactHeartRate(ref.read(healthKitBridgeProvider));
      await _backfillSessionMetrics(powerSyncDatabase);
      if (wroteZones) _showBackfillDone();
    } catch (error) {
      if (!_disposed) {
        state = MetricsBackfillStatus(label: '$error', failed: true);
      }
      rethrow;
    } finally {
      keepBackfillAlive.close();
    }
  }

  Future<bool> _writeExpandedZoneTimes(
    PowerSyncDatabase powerSyncDatabase,
    void Function(int done, int total)? onZoneProgress,
  ) async {
    final cardioRepository = CardioRepositoryPowerSync(powerSyncDatabase);
    final missingCardioCount = await cardioRepository
        .watchWorkoutsMissingMetricsCount()
        .first;
    if (missingCardioCount == 0) return false;

    if (!_disposed) {
      state = const MetricsBackfillStatus(
        inProgress: true,
        label: 'Computing heart-rate zones…',
      );
    }
    final outcome = await cardioRepository.backfillMissingZonesNewestFirst(
      ref.read(healthKitBridgeProvider),
      onProgress: (done, total) {
        onZoneProgress?.call(done, total);
        if (_disposed) return;
        state = MetricsBackfillStatus(
          inProgress: true,
          label: 'Zones · $done of $total · newest first',
        );
      },
    );
    if (outcome.failureMessage != null) {
      throw ZoneComputeFailed(outcome.failureMessage!);
    }
    if (outcome.markedUnreadable > 0) {
      _showUnreadableHeartRate(outcome.markedUnreadable);
    }
    return true;
  }

  void _showUnreadableHeartRate(int markedUnreadable) {
    final workouts = markedUnreadable == 1 ? 'workout' : 'workouts';
    if (!_disposed) {
      state = MetricsBackfillStatus(
        label:
            'Done. Apple Health had no heart rate for $markedUnreadable $workouts.',
      );
    }
    Future.delayed(const Duration(seconds: 3), () {
      if (!_disposed) state = const MetricsBackfillStatus.idle();
    });
  }

  void _showBackfillDone() {
    if (!_disposed) {
      state = const MetricsBackfillStatus(inProgress: false, label: 'Done');
    }
    Future.delayed(const Duration(seconds: 3), () {
      if (!_disposed) state = const MetricsBackfillStatus.idle();
    });
  }

  Future<void> _backfillSessionMetrics(PowerSyncDatabase powerSyncDatabase) {
    final templateRepo = ref.read(templateRepositoryPowerSyncProvider);
    return SessionRepositoryPowerSync(
      powerSyncDatabase,
      templateRepo,
    ).backfillMissingMetrics();
  }
}

class MetricsBackfillStatus {
  const new({this.inProgress = false, this.label = '', this.failed = false});
  const new idle() : inProgress = false, label = '', failed = false;

  final bool inProgress;
  final String label;
  final bool failed;
}

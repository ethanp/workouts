import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/timer_follows_session_provider.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/notifications/timer_notification_service.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';

const _squat = WorkoutExercise(
  id: 'squat',
  name: 'Back Squat',
  modality: ExerciseModality.reps,
  prescription: '',
  targetSets: 3,
  restDuration: Duration(minutes: 2),
);

void main() {
  late ActiveTimerStore store;
  late _Notifications notifications;
  late _SessionUnderTest session;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    store = ActiveTimerStore(preferences);
    notifications = _Notifications();
    session = _SessionUnderTest();
    container = ProviderContainer.test(
      overrides: [
        activeSessionProvider.overrideWith(() => session),
        activeTimerStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(preferences),
        timerNotificationServiceProvider.overrideWithValue(notifications),
      ],
    );
    container.listen(timerFollowsSessionProvider, (_, _) {});
    await pumpEventQueue();
  });

  Future<void> startRest() => store.write(
    ActiveTimerRecord(
      sessionId: 'session',
      blockId: 'lifts',
      exerciseId: 'squat',
      phase: TimerPhase.rest,
      endsAt: DateTime.now().add(const Duration(seconds: 90)),
    ),
  );

  test('pausing the session holds the timer and its notification until the '
      'session resumes', () async {
    await startRest();

    session.show(pausedAt: DateTime.now());
    await pumpEventQueue();

    expect(store.read()!.endsAt, isNull);
    expect(store.read()!.pausedRemaining!.inSeconds, closeTo(90, 1));
    expect(notifications.pendingEndsAt, isNull);

    session.show();
    await pumpEventQueue();

    final DateTime endsAt = store.read()!.endsAt!;
    expect(endsAt.difference(DateTime.now()).inSeconds, closeTo(90, 1));
    expect(notifications.pendingEndsAt, endsAt);
  });

  test(
    'a pause made earlier elsewhere holds what was left at that time',
    () async {
      await startRest();

      session.show(
        pausedAt: DateTime.now().subtract(const Duration(seconds: 30)),
      );
      await pumpEventQueue();

      expect(store.read()!.pausedRemaining!.inSeconds, closeTo(120, 1));
    },
  );

  test('rest after a set logged while paused waits for the session', () async {
    session.show(pausedAt: DateTime.now());
    await pumpEventQueue();

    session.show(pausedAt: DateTime.now(), loggedSets: 1);
    await pumpEventQueue();

    expect(store.read()!.phase, TimerPhase.rest);
    expect(store.read()!.endsAt, isNull);
    expect(notifications.pendingEndsAt, isNull);

    session.show(loggedSets: 1);
    await pumpEventQueue();

    expect(store.read()!.endsAt, isNotNull);
    expect(notifications.pendingEndsAt, store.read()!.endsAt);
  });

  test(
    'a timer the user paused stays paused when the session resumes',
    () async {
      await store.write(
        const ActiveTimerRecord(
          sessionId: 'session',
          blockId: 'lifts',
          exerciseId: 'squat',
          phase: TimerPhase.rest,
          pausedRemaining: Duration(seconds: 40),
        ),
      );

      session.show(pausedAt: DateTime.now());
      await pumpEventQueue();
      session.show();
      await pumpEventQueue();

      expect(store.read()!.pausedRemaining, const Duration(seconds: 40));
      expect(notifications.pendingEndsAt, isNull);
    },
  );
}

Session _session({DateTime? pausedAt, int loggedSets = 0}) => Session(
  id: 'session',
  templateId: 'template',
  startedAt: DateTime.now().subtract(const Duration(minutes: 10)),
  isPaused: pausedAt != null,
  pausedAt: pausedAt,
  blocks: [
    SessionBlock(
      id: 'lifts',
      sessionId: 'session',
      type: WorkoutBlockType.strength,
      blockIndex: 0,
      exercises: const [_squat],
      targetDuration: const Duration(minutes: 30),
      logs: [
        for (var setIndex = 0; setIndex < loggedSets; setIndex++)
          SessionSetLog(
            id: 'log-$setIndex',
            sessionBlockId: 'lifts',
            exerciseId: 'squat',
            setIndex: setIndex,
            reps: 5,
            loggedAt: DateTime.now(),
          ),
      ],
    ),
  ],
);

class _SessionUnderTest() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => _session();

  void show({DateTime? pausedAt, int loggedSets = 0}) =>
      state = AsyncData(_session(pausedAt: pausedAt, loggedSets: loggedSets));
}

class _Notifications() extends TimerNotificationService {
  DateTime? pendingEndsAt;

  @override
  Future<void> scheduleAt({
    required DateTime endsAt,
    required String body,
  }) async => pendingEndsAt = endsAt;

  @override
  Future<void> cancel() async => pendingEndsAt = null;
}

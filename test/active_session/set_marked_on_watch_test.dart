import 'dart:async';

import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/next_set_drafts.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise/timer_follows_session_provider.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';
import 'package:workouts/services/watch_command.dart';

class _Database() extends Fake implements PowerSyncDatabase;

/// Keeps the one session in memory.
class _SessionRepository(var Session session)
    extends Fake
    implements SessionRepositoryPowerSync {
  int pauses = 0;

  @override
  Stream<void> watchForSessionChanges() => const Stream.empty();

  @override
  Stream<Session> watchSessionById(String sessionId) => const Stream.empty();

  @override
  Future<Session?> fetchResumableSession() async => session;

  @override
  Future<Session> fetchSessionById(String sessionId) async => session;

  @override
  Future<void> pauseSession(Session session) async => pauses++;

  @override
  Future<void> logSet({
    required Session session,
    required SessionSetLog setLog,
  }) async => _replaceLogs((logs) => [...logs, setLog]);

  @override
  Future<void> unlogSet({
    required Session session,
    required SessionBlock block,
    required WorkoutExercise exercise,
  }) async => _replaceLogs((logs) => logs.sublist(0, logs.length - 1));

  void _replaceLogs(
    List<SessionSetLog> Function(List<SessionSetLog> logs) change,
  ) {
    final SessionBlock block = session.blocks.single;
    session = session.copyWith(
      blocks: [block.copyWith(logs: change(block.logs))],
    );
  }
}

const _rest = Duration(seconds: 90);

final _session = Session(
  id: 'session',
  templateId: 'template',
  startedAt: DateTime.utc(2026, 12, 23, 9),
  blocks: [
    SessionBlock(
      id: 'lift',
      sessionId: 'session',
      type: WorkoutBlockType.strength,
      blockIndex: 0,
      exercises: [
        WorkoutExercise(
          id: 'squat',
          name: 'Barbell back squat',
          modality: ExerciseModality.reps,
          prescription: '2 x 5',
          setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
          restDuration: _rest,
          plannedSets: [
            for (var set = 0; set < 2; set++)
              PlannedSet(reps: 5, weight: Weight.pounds(115)),
          ],
        ),
      ],
      logs: const [],
      targetDuration: const Duration(minutes: 10),
    ),
  ],
);

void main() {
  late _SessionRepository repository;
  late ActiveTimerStore timerStore;
  late SharedPreferences preferences;
  late StreamController<WatchCommand> watch;
  late DateTime lastMarkedAt;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    timerStore = ActiveTimerStore(preferences);
    repository = _SessionRepository(_session);
    watch = StreamController();
    lastMarkedAt = clock.now().subtract(const Duration(seconds: 20));
  });

  ProviderContainer startApp() {
    final container = ProviderContainer.test(
      overrides: [
        powerSyncDatabaseProvider.overrideWith((_) async => _Database()),
        sessionRepositoryPowerSyncProvider.overrideWithValue(repository),
        activeTimerStoreProvider.overrideWithValue(timerStore),
        sharedPreferencesProvider.overrideWithValue(preferences),
        watchCommandStreamProvider.overrideWith((_) => watch.stream),
      ],
    );
    container.listen(timerFollowsSessionProvider, (_, _) {});
    return container;
  }

  SetMarkedOnWatch mark(
    int setIndex, {
    required bool isDone,
    String sessionId = 'session',
    DateTime? markedAt,
  }) => SetMarkedOnWatch(
    sessionId: sessionId,
    blockId: 'lift',
    exerciseId: 'squat',
    setIndex: setIndex,
    isDone: isDone,
    markedAt:
        markedAt ??
        (lastMarkedAt = lastMarkedAt.add(const Duration(seconds: 1))),
  );

  List<SessionSetLog> logs() => repository.session.blocks.single.logs;

  test('a completed set is logged with the values and time from the Watch, '
      'and rest counts from that time', () async {
    startApp();
    await pumpEventQueue();
    final done = mark(0, isDone: true);
    watch.add(done);
    await pumpEventQueue();

    expect(logs().single.reps, 5);
    expect(logs().single.weight?.pounds, closeTo(115, 0.01));
    expect(logs().single.loggedAt, done.markedAt);
    final ActiveTimerRecord rest = timerStore.read()!;
    expect(rest.phase, TimerPhase.rest);
    expect(rest.endsAt, done.markedAt.add(_rest));
  });

  test('a set completed on the Watch saves what was dialed in on the phone, '
      'even after the app restarts', () async {
    final ProviderContainer beforeRestart = startApp();
    await beforeRestart
        .read(nextSetDraftsProvider.notifier)
        .update(
          ExerciseSetPlanContext(
            block: _session.blocks.single,
            exercise: _session.blocks.single.exercises.single,
          ),
          SetLogInput(reps: 8, weight: Weight.pounds(135)),
        );
    beforeRestart.dispose();

    watch = StreamController();
    startApp();
    await pumpEventQueue();
    watch.add(mark(0, isDone: true));
    await pumpEventQueue();

    expect(logs().single.reps, 8);
    expect(logs().single.weight?.pounds, closeTo(135, 0.01));
  });

  test('undo removes the set and its rest, and it can be done again', () async {
    startApp();
    await pumpEventQueue();
    watch.add(mark(0, isDone: true));
    watch.add(mark(0, isDone: false));
    await pumpEventQueue();
    expect(logs(), isEmpty);
    expect(timerStore.read(), isNull);

    watch.add(mark(0, isDone: true));
    await pumpEventQueue();
    expect(logs(), hasLength(1));
  });

  test('no rest follows the last set', () async {
    startApp();
    await pumpEventQueue();
    watch.add(mark(0, isDone: true));
    watch.add(mark(1, isDone: true));
    await pumpEventQueue();
    expect(logs(), hasLength(2));
    expect(timerStore.read(), isNull);
  });

  test('a mark that repeats, is out of date, or names another session changes '
      'nothing', () async {
    startApp();
    await pumpEventQueue();
    final done = mark(0, isDone: true);
    final undone = mark(0, isDone: false);
    watch
      ..add(done)
      ..add(done)
      ..add(mark(0, isDone: true, markedAt: clock.now()))
      ..add(mark(5, isDone: false, markedAt: clock.now()));
    await pumpEventQueue();
    expect(logs(), hasLength(1));

    // Queued out of reach, and overtaken by the marks above.
    watch.add(undone);
    watch.add(
      mark(
        1,
        isDone: true,
        sessionId: 'older',
        markedAt: clock.now().add(const Duration(seconds: 1)),
      ),
    );
    await pumpEventQueue();
    expect(logs(), hasLength(1));
  });

  test('a set marked while the app was not running is logged once the session '
      'loads, without a rest that is already over', () async {
    final longAgo = clock.now().subtract(const Duration(minutes: 10));
    watch.add(mark(0, isDone: true, markedAt: longAgo));
    startApp();
    await pumpEventQueue();
    expect(logs().single.loggedAt, longAgo);
    expect(timerStore.read(), isNull);
  });

  test('pausing twice in a row on the Watch pauses twice', () async {
    startApp();
    await pumpEventQueue();
    for (var pause = 0; pause < 2; pause++) {
      watch.add(WorkoutPausedOnWatch());
      await pumpEventQueue();
    }
    expect(repository.pauses, 2);
  });

  test('reads the messages the Watch sends', () {
    final command = WatchCommand.tryFromMessage({
      'command': 'markSet',
      'sessionId': 'session',
      'blockId': 'lift',
      'exerciseId': 'squat',
      'setIndex': 1,
      'isDone': true,
      'markedAt': 1798016400.25,
    });
    expect(
      command,
      isA<SetMarkedOnWatch>()
          .having((mark) => mark.setIndex, 'setIndex', 1)
          .having(
            (mark) => mark.markedAt.millisecondsSinceEpoch,
            'markedAt',
            1798016400250,
          ),
    );
    expect(WatchCommand.tryFromMessage({'command': 'dance'}), isNull);
  });
}

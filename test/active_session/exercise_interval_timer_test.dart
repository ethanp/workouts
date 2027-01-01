import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/exercise_interval_timer.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/notifications/timer_notification_service.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';

const _identity = TimerIdentity(
  sessionId: 'session',
  blockId: 'block',
  exerciseId: 'lift',
);

void main() {
  late ActiveTimerStore store;
  late int loggedSets;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ActiveTimerStore(await SharedPreferences.getInstance());
    loggedSets = 0;
  });

  Future<void> pumpTimer(WidgetTester tester, {Duration? workDuration}) async {
    final exercise = WorkoutExercise(
      id: 'lift',
      name: 'Barbell Back Squat',
      modality: ExerciseModality.reps,
      prescription: '',
      targetSets: 3,
      setupDuration: const Duration(seconds: 10),
      workDuration: workDuration,
    );
    // Outlives the widget tree, as the app's does: the timer releases its
    // slot a frame after it is disposed.
    final container = ProviderContainer(
      overrides: [
        activeTimerStoreProvider.overrideWithValue(store),
        timerNotificationServiceProvider.overrideWithValue(
          TimerNotificationService(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ExerciseIntervalTimer(
              identity: _identity,
              planContext: ExerciseSetPlanContext(
                block: SessionBlock(
                  id: 'block',
                  sessionId: 'session',
                  type: WorkoutBlockType.strength,
                  blockIndex: 0,
                  exercises: [exercise],
                  logs: const [],
                  targetDuration: const Duration(minutes: 30),
                ),
                exercise: exercise,
              ),
              isNextRecommended: true,
              onCompleted: () async => loggedSets++,
              builder: (countdown) => Column(
                children: [
                  Text(countdown.phase.name),
                  TextButton(
                    onPressed: countdown.onSkipped,
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The countdown runs on the wall clock, so move its end into the past, then
  /// let it tick.
  Future<void> runOutCountdown(WidgetTester tester) async {
    await store.write(
      ActiveTimerRecord(
        sessionId: 'session',
        blockId: 'block',
        exerciseId: 'lift',
        phase: store.read()!.phase,
        endsAt: clock.now().subtract(const Duration(seconds: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a lift with setup time starts no countdown', (tester) async {
    await pumpTimer(tester);

    expect(find.text('idle'), findsOneWidget);
    expect(store.read(), isNull);
  });

  testWidgets('a stored ready countdown on a lift does not log', (
    tester,
  ) async {
    await store.write(
      ActiveTimerRecord(
        sessionId: 'session',
        blockId: 'block',
        exerciseId: 'lift',
        phase: TimerPhase.setup,
        endsAt: clock.now().subtract(const Duration(minutes: 1)),
      ),
    );

    await pumpTimer(tester);
    await tester.pump();

    expect(find.text('idle'), findsOneWidget);
    expect(loggedSets, 0);
  });

  testWidgets('timed work logs the set only when the work runs out', (
    tester,
  ) async {
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));

    await runOutCountdown(tester);
    expect(find.text('work'), findsOneWidget);
    expect(loggedSets, 0);

    await runOutCountdown(tester);
    expect(loggedSets, 1);
  });

  testWidgets('rest that starts elsewhere replaces running work, which then '
      'does not log', (tester) async {
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));
    await runOutCountdown(tester);
    expect(find.text('work'), findsOneWidget);

    await store.write(
      ActiveTimerRecord(
        sessionId: 'session',
        blockId: 'block',
        exerciseId: 'lift',
        phase: TimerPhase.rest,
        endsAt: clock.now().add(const Duration(seconds: 5)),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('rest'), findsOneWidget);
    await runOutCountdown(tester);
    expect(loggedSets, 0);
  });

  testWidgets("another exercise's timer stops this one and is kept", (
    tester,
  ) async {
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));
    final other = ActiveTimerRecord(
      sessionId: 'session',
      blockId: 'block',
      exerciseId: 'row',
      phase: TimerPhase.rest,
      endsAt: clock.now().add(const Duration(minutes: 1)),
    );
    await store.write(other);
    await tester.pump();
    await tester.pump();
    expect(find.text('setup'), findsNothing);
    expect(store.read()?.exerciseId, 'row');
  });

  testWidgets('a timed set does not start counting while the session is '
      'paused', (tester) async {
    await store.holdForSessionPause(clock.now());
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));
    await tester.pump();

    final ActiveTimerRecord held = store.read()!;
    expect(held.isHeldBySessionPause, isTrue);
    expect(held.endsAt, isNull);
  });

  testWidgets('skipping ends getting ready but never logs a running hold', (
    tester,
  ) async {
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('work'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('work'), findsOneWidget);
    expect(loggedSets, 0);
  });
}

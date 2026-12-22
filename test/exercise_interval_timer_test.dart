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
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The countdown runs on the wall clock, so skip to its end by hand.
  Future<void> runOutCountdown(WidgetTester tester) async {
    await tester.tap(find.text('-10s'));
    await tester.pump();
  }

  testWidgets('the ready countdown on a lift does not log the set', (
    tester,
  ) async {
    await pumpTimer(tester);
    expect(find.text('Setup'), findsOneWidget);

    await runOutCountdown(tester);

    expect(find.text('Go'), findsOneWidget);
    expect(loggedSets, 0);
  });

  testWidgets('a ready countdown that ran out while quit does not log', (
    tester,
  ) async {
    await store.write(
      ActiveTimerRecord(
        sessionId: 'session',
        blockId: 'block',
        exerciseId: 'lift',
        phase: TimerPhase.setup,
        endsAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    );

    await pumpTimer(tester);
    await tester.pump();

    expect(find.text('Go'), findsOneWidget);
    expect(loggedSets, 0);
  });

  testWidgets('timed work logs the set only when the work runs out', (
    tester,
  ) async {
    await pumpTimer(tester, workDuration: const Duration(seconds: 10));

    await runOutCountdown(tester);
    expect(find.text('Work'), findsOneWidget);
    expect(loggedSets, 0);

    await runOutCountdown(tester);
    expect(loggedSets, 1);
  });
}

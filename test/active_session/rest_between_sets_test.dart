import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/log_set_button.dart';
import 'package:workouts/features/active_session/exercise/rest_purpose.dart';
import 'package:workouts/features/active_session/exercise/timer_reading.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/features/active_session/session_resume_screen.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/services/notifications/timer_notification_service.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';

import '../support/rendered_screen.dart';

const _rest = Duration(minutes: 2);

/// When every test's timers and logged sets are measured from.
late DateTime _testStartedAt;

final _squat = WorkoutExercise(
  id: 'squat',
  name: 'Back Squat',
  modality: ExerciseModality.reps,
  prescription: '3 x 5',
  trainingKind: TrainingKind.gymStrength,
  muscleGroup: MuscleGroup.legs,
  setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
  restDuration: _rest,
  plannedSets: [
    PlannedSet(type: PlannedSetType.warmup, reps: 5, weight: Weight.pounds(95)),
    for (var set = 0; set < 3; set++)
      PlannedSet(reps: 5, weight: Weight.pounds(135), targetIntensity: 'RIR 3'),
  ],
);

final _latPulldown = WorkoutExercise(
  id: 'pulldown',
  name: 'Lat Pulldown',
  modality: ExerciseModality.reps,
  prescription: '3 x 10',
  setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
  equipmentWeights: const EquipmentWeights(
    step: WeightStep(5, WeightUnit.kilograms),
    shownIn: WeightUnit.pounds,
  ),
  plannedSets: List.filled(
    3,
    const PlannedSet(reps: 10, weight: Weight.kilograms(30)),
  ),
);

Finder _button(String label) => find.bySemanticsLabel(label);

const _plank = WorkoutExercise(
  id: 'plank',
  name: 'Forearm Plank',
  modality: ExerciseModality.hold,
  prescription: '3 x 30s',
  trainingKind: TrainingKind.pilatesBall,
  muscleGroup: MuscleGroup.core,
  setMetricsStyle: ExerciseSetMetricsStyle.durationOnly,
  setupDuration: Duration(seconds: 10),
  workDuration: Duration(seconds: 30),
  restDuration: Duration(seconds: 30),
  plannedSets: [
    PlannedSet(duration: Duration(seconds: 30)),
    PlannedSet(duration: Duration(seconds: 30)),
    PlannedSet(duration: Duration(seconds: 30)),
  ],
);

void main() {
  late ActiveTimerStore store;
  late SharedPreferences preferences;

  setUp(() async {
    _testStartedAt = clock.now();
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    store = ActiveTimerStore(preferences);
  });

  Future<void> showSession(
    WidgetTester tester, {
    required List<WorkoutExercise> exercises,
    required List<Duration> setsLoggedAgo,
    int? repsLogged,
    required Future<void> Function(ERenderedScreen rendered) body,
    EScreenFixture screen = EScreenFixture.ethansIphone,
  }) => showWorkoutsScreen(
    tester,
    screen: screen,
    home: const ColoredBox(
      color: EColors.background,
      child: SessionResumeScreen(sessionId: 'session'),
    ),
    overrides: [
      activeSessionProvider.overrideWith(
        () => _SessionInProgress(exercises, setsLoggedAgo, repsLogged),
      ),
      activeTimerStoreProvider.overrideWithValue(store),
      sharedPreferencesProvider.overrideWithValue(preferences),
      timerNotificationServiceProvider.overrideWithValue(
        TimerNotificationService(),
      ),
      watchHeartRateRecordingProvider.overrideWith((ref) {}),
      heartRateSamplesStreamProvider('session')
          .overrideWith((ref) => Stream.value(const [])),
      watchConnectionStatusProvider.overrideWith((ref) => Stream.value(false)),
      exerciseCuesProvider.overrideWith((_, _) => Stream.value(const [])),
    ],
    body: (rendered) async {
      await body(rendered);
      await tester.pumpWidget(const SizedBox());
    },
  );

  Future<void> storeTimer(
    String exerciseId,
    TimerPhase phase,
    Duration left, {
    bool isPaused = false,
  }) => store.write(
    ActiveTimerRecord(
      sessionId: 'session',
      blockId: 'block',
      exerciseId: exerciseId,
      phase: phase,
      endsAt: isPaused ? null : _testStartedAt.add(left),
      pausedRemaining: isPaused ? left : null,
    ),
  );

  testWidgets('rest counts down between the sets, then says ready, without '
      'moving the log button', (tester) async {
    await storeTimer('squat', TimerPhase.rest, const Duration(seconds: 72));
    await showSession(
      tester,
      exercises: [_squat, _plank],
      setsLoggedAgo: const [Duration(seconds: 205), Duration(seconds: 48)],
      body: (rendered) async {
        expect(find.text('of 2:00'), findsOneWidget);
        expect(
          find.text('Gives your legs time for five more steady reps.'),
          findsOneWidget,
        );
        expect(find.text('2:37 between sets'), findsOneWidget);
        final Finder logButton = find.byType(LogSetButton).first;
        final Offset whileResting = tester.getTopLeft(logButton);
        await rendered.capture('rest_resting');

        await tester.tap(find.text('+30 s'));
        await rendered.settle();
        expect(find.text('of 2:30'), findsOneWidget);
        // 72 s left plus 30, measured from the stored start so that a slow
        // machine cannot change the answer.
        expect(
          store.read()!.endsAt!.difference(_testStartedAt).inSeconds,
          inInclusiveRange(101, 102),
        );

        await tester.tap(find.text('Skip'));
        await rendered.settle();
        expect(find.text('Ready when you are'), findsOneWidget);
        expect(find.textContaining('rested 0:'), findsOneWidget);
        expect(store.read(), isNull);
        expect(find.text('2 of 4 sets · rest 2:00'), findsOneWidget);
        expect(tester.getTopLeft(logButton), whileResting);
        await rendered.capture('rest_ready');
      },
    );
  });

  testWidgets('the rest line counts the reps the log button is about to log', (
    tester,
  ) async {
    await storeTimer('squat', TimerPhase.rest, const Duration(seconds: 111));
    await showSession(
      tester,
      exercises: [_squat],
      setsLoggedAgo: const [Duration(minutes: 3), Duration(seconds: 9)],
      repsLogged: 3,
      body: (rendered) async {
        expect(find.text('Log 3 x 135 lb'), findsOneWidget);
        expect(
          find.text('Gives your legs time for three more steady reps.'),
          findsOneWidget,
        );
        await rendered.capture('rest_after_fewer_reps');

        await tester.tap(_button('More reps').first);
        await tester.pump();
        expect(find.text('Log 4 x 135 lb'), findsOneWidget);
        expect(
          find.text('Gives your legs time for four more steady reps.'),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('a paused rest left by an older version can be resumed', (
    tester,
  ) async {
    await storeTimer(
      'squat',
      TimerPhase.rest,
      const Duration(seconds: 50),
      isPaused: true,
    );
    await showSession(
      tester,
      exercises: [_squat],
      setsLoggedAgo: const [Duration(minutes: 3)],
      body: (rendered) async {
        await tester.tap(find.widgetWithText(TimerButton, 'Resume'));
        await rendered.settle();
        expect(store.read()!.isPaused, isFalse);
        expect(find.text('+30 s'), findsOneWidget);
      },
    );
  });

  testWidgets('a hold counts under its own set', (tester) async {
    await storeTimer('plank', TimerPhase.work, const Duration(seconds: 18));
    await showSession(
      tester,
      exercises: [_plank, _squat],
      setsLoggedAgo: const [Duration(seconds: 50)],
      body: (rendered) async {
        expect(find.text('of 0:30'), findsOneWidget);
        expect(find.text('Ready when you are'), findsNothing);
        await rendered.capture('rest_hold');
        await tester.tap(find.widgetWithText(TimerButton, 'Pause'));
        await rendered.settle();
        expect(find.widgetWithText(TimerButton, 'Resume'), findsOneWidget);
        await rendered.capture('rest_hold_paused');
      },
    );
  });

  testWidgets(
    'a lat pulldown steps along its metric stack, and the button says '
    'what is logged',
    (tester) async {
      await showSession(
        tester,
        exercises: [_latPulldown, _squat],
        setsLoggedAgo: const [Duration(minutes: 3)],
        body: (rendered) async {
          expect(find.text('lb · 30 kg'), findsOneWidget);
          await rendered.capture('set_values_pulldown');
          await tester.tap(_button('More weight').first);
          await tester.pump();
          expect(find.text('Log 10 x 77 lb'), findsOneWidget);

          final held = await tester.startGesture(
            tester.getCenter(_button('Less reps').first),
          );
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 150));
          await tester.pump(const Duration(milliseconds: 150));
          await held.up();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Log 7 x 77 lb'), findsOneWidget);

          final Finder weightField = find.byType(TextField).at(1);
          await tester.enterText(weightField, '88');
          await tester.pump();
          expect(find.text('lb · 40 kg'), findsOneWidget);
          await tester.enterText(weightField, '');
          await tester.pump();
          expect(find.text('Log 7 reps'), findsOneWidget);
          await tester.enterText(weightField, '60');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pump();
          expect(find.text('Log 7 x 60 lb'), findsOneWidget);
          await tester.tap(_button('Less weight').first);
          await tester.pump();
          expect(find.text('Log 7 x 55 lb'), findsOneWidget);
        },
      );
    },
  );

  testWidgets('the weight step is chosen from the exercise menu', (
    tester,
  ) async {
    await showSession(
      tester,
      exercises: [_squat],
      setsLoggedAgo: const [Duration(minutes: 3)],
      body: (rendered) async {
        await tester.tap(find.byTooltip('Exercise actions').first);
        await rendered.settle();
        await rendered.capture('weight_step_menu');
        await tester.tap(find.text('Weight step · 5 lb'));
        await rendered.settle();
        await tester.tap(find.text('5 kg'));
        await rendered.settle();
        expect(
          find.text('Your choices: 11, 22, 33, 44, 55, 66 lb and up'),
          findsOneWidget,
        );
        await rendered.capture('weight_step_sheet');
        await tester.tap(find.text('Other'));
        await rendered.settle();
        await rendered.capture('weight_step_other');
        await tester.enterText(find.byType(TextField).last, 'x');
        await rendered.settle();
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
              .onPressed,
          isNull,
        );
        await tester.tap(find.text('5 kg'));
        await rendered.settle();
        await tester.tap(find.text('Save'));
        await rendered.settle();
        expect(find.text('lb · 43.1 kg'), findsOneWidget);
      },
    );
  });

  testWidgets('the first set has no rest above it', (tester) async {
    await showSession(
      tester,
      exercises: [_squat, _plank],
      setsLoggedAgo: const [],
      body: (rendered) async {
        expect(find.text('Ready when you are'), findsNothing);
        await rendered.captureScrolled('rest_first_set');
      },
    );
  });

  testWidgets('resting fits a Mac window', (tester) async {
    await storeTimer('squat', TimerPhase.rest, const Duration(seconds: 72));
    await showSession(
      tester,
      screen: EScreenFixture.macWindow(width: 720, height: 900, pixelRatio: 2),
      exercises: [_squat, _plank],
      setsLoggedAgo: const [Duration(seconds: 205), Duration(seconds: 48)],
      body: (rendered) => rendered.capture('rest_mac'),
    );
  });

  test('what rest is for depends on the exercise and the next set', () {
    String purpose(WorkoutExercise exercise, {int logged = 1}) => RestPurpose(
      ExerciseSetPlanContext(
        exercise: exercise,
        block: _block([exercise], List.filled(logged, Duration.zero)),
      ),
      nextSetReps: 5,
    ).sentence;

    expect(purpose(_squat), contains('your legs time for five more'));
    expect(
      purpose(_squat.copyWith(restDuration: const Duration(seconds: 30))),
      'A short breather that keeps you warm.',
    );
    expect(
      purpose(_squat.copyWith(trainingKind: TrainingKind.chiGongMobility)),
      'A breath, then the same easy range.',
    );
    expect(
      purpose(_squat.copyWith(sidedness: Sidedness.oneSideAtATime)),
      'A moment to switch sides and settle in.',
    );
    expect(
      purpose(_squat.copyWith(sidedness: Sidedness.oneSideAtATime), logged: 2),
      contains('your legs'),
    );
  });
}

SessionBlock _block(
  List<WorkoutExercise> exercises,
  List<Duration> setsLoggedAgo, [
  int? repsLogged,
]) => SessionBlock(
  id: 'block',
  sessionId: 'session',
  type: WorkoutBlockType.strength,
  blockIndex: 0,
  exercises: exercises,
  targetDuration: const Duration(minutes: 30),
  logs: [
    for (final (setIndex, ago) in setsLoggedAgo.indexed)
      SessionSetLog(
        id: 'log-$setIndex',
        sessionBlockId: 'block',
        exerciseId: exercises.first.id,
        setIndex: setIndex,
        reps:
            repsLogged ?? exercises.first.plannedSetForLogIndex(setIndex)?.reps,
        weight: exercises.first.plannedSetForLogIndex(setIndex)?.weight,
        duration: exercises.first.plannedSetForLogIndex(setIndex)?.duration,
        loggedAt: _testStartedAt.subtract(ago),
      ),
  ],
);

/// The first of [_exercises] has a set logged each of [_setsLoggedAgo].
class _SessionInProgress(
  final List<WorkoutExercise> _exercises,
  final List<Duration> _setsLoggedAgo, [
  final int? _repsLogged,
]) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => Session(
    id: 'session',
    templateId: 'template',
    startedAt: clock.now().subtract(const Duration(minutes: 24)),
    blocks: [_block(_exercises, _setsLoggedAgo, _repsLogged)],
  );

  @override
  Future<void> setEquipmentWeights(
    WorkoutExercise exercise,
    EquipmentWeights equipmentWeights,
  ) async {
    final changed = [
      for (final each in _exercises)
        each.id == exercise.id
            ? each.copyWith(equipmentWeights: equipmentWeights)
            : each,
    ];
    state = AsyncValue.data(
      state.value!.copyWith(blocks: [_block(changed, _setsLoggedAgo)]),
    );
  }
}

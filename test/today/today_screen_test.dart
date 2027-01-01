import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/library/today_workout_provider.dart';
import 'package:workouts/features/today/run_plan_card.dart';
import 'package:workouts/features/today/today_screen.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

const _locations = [
  TrainingLocation(id: 'home', name: 'Home', equipment: 'kettlebells 16 kg'),
  TrainingLocation(id: 'gym', name: 'Gym', equipment: 'barbell, rack'),
];

const _sessionTemplate = 'made-up-built';

final _built = WorkoutTemplate(
  id: _sessionTemplate,
  name: 'Squats and core',
  goal: 'Strength',
  request: 'something short at the gym',
  blocks: [
    WorkoutBlock(
      id: 'warmup',
      type: WorkoutBlockType.warmup,
      title: 'Warm-up',
      targetDuration: const Duration(minutes: 8),
      exercises: [
        MadeUpPerson.weightedExercise(
          name: 'Serratus Wall Slides',
          weight: Weight.pounds(0),
        ),
      ],
    ),
    WorkoutBlock(
      id: 'main',
      type: WorkoutBlockType.strength,
      title: 'Main lift',
      targetDuration: const Duration(minutes: 22),
      exercises: [MadeUpPerson.backSquat(pounds: 140)],
    ),
    WorkoutBlock(
      id: 'core',
      type: WorkoutBlockType.core,
      title: 'Core circuit',
      rounds: 3,
      targetDuration: const Duration(minutes: 10),
      exercises: [
        MadeUpPerson.weightedExercise(
          name: 'Kettlebell Suitcase Carry',
          equipment: 'Kettlebell',
          weight: Weight.kilograms(16),
        ),
        MadeUpPerson.weightedExercise(
          name: 'Pilates Forearm Plank',
          weight: Weight.pounds(0),
        ),
      ],
    ),
  ],
);

class _ActiveSession(final Session? session) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => session;
}

class _RecordingBuild(final SessionBuild initial) extends SessionBuildNotifier {
  static final List<SessionRequest> submitted = [];

  @override
  SessionBuild build() => initial;

  @override
  Future<void> submit(SessionRequest request) async => submitted.add(request);
}

List<Override> _overrides(
  MadeUpPerson person, {
  TodayWorkoutReference? reference,
  Session? active,
  SessionBuild build = const SessionBuildIdle(),
  DateTime? now,
  List<QuickDoMark> marks = const [],
  List<BodyCheckIn> checkIns = const [],
}) => [
  trainingHistoryProvider.overrideWith(
    (ref) async => now == null
        ? person.history
        : TrainingHistory(
            sessions: person.sessions,
            checkIns: checkIns,
            now: now,
          ),
  ),
  activeSessionProvider.overrideWith(() => _ActiveSession(active)),
  todayWorkoutReferenceProvider.overrideWith((ref) => Stream.value(reference)),
  workoutTemplatesProvider.overrideWith((ref) => Stream.value([_built])),
  locationsProvider.overrideWith((ref) => Stream.value(_locations)),
  sessionBuildProvider.overrideWith(() => _RecordingBuild(build)),
  quickDoMarksProvider.overrideWithValue(AsyncData(marks)),
  runPlanProvider.overrideWith(
    (ref) async => RunPlan.byFixedRules(
      await ref.watch(trainingHistoryProvider.future),
      const SymptomLog(),
    ),
  ),
];

/// Renders one state on the phone and then in a Mac window.
void _renderState(
  String state,
  List<Override> Function() overrides,
  void Function(WidgetTester tester) expectations,
) {
  testWidgets('$state, on phone and Mac', (tester) async {
    final screens = {
      'phone': EScreenFixture.ethansIphone,
      'mac': EScreenFixture.macWindow(width: 1100, height: 800),
    };
    for (final MapEntry(key: device, value: screen) in screens.entries) {
      await showWorkoutsScreen(
        tester,
        screen: screen,
        overrides: overrides(),
        home: const EScaffoldShell(body: TodayScreen()),
        body: (rendered) async {
          expectations(tester);
          await rendered.captureScrolled('today_${state}_$device');
        },
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

/// Started 25 minutes ago, with two sets logged.
Session _openSession() =>
    MadeUpPerson.session(
      daysAgo: 0,
      exercises: [MadeUpPerson.backSquat(pounds: 135)],
      loggedSets: 2,
      isComplete: false,
    ).copyWith(
      templateId: _sessionTemplate,
      startedAt: clock.now().subtract(const Duration(minutes: 25)),
    );

/// A made-up session finished today, whenever the test runs.
Session _finishedToday() {
  final now = clock.now();
  return MadeUpPerson.session(
    daysAgo: 0,
    exercises: [MadeUpPerson.backSquat(pounds: 95)],
  ).copyWith(templateId: _sessionTemplate, startedAt: now, completedAt: now);
}

TodayWorkoutReference _referenceForToday() => TodayWorkoutReference(
  dayKey: clock.now().dayKey,
  templateId: _sessionTemplate,
  request: 'something short at the gym',
  reason:
      'You asked for something short at the gym, and your legs are due some '
      'heavier work.',
);

void main() {
  setUp(_RecordingBuild.submitted.clear);

  _renderState('ask', () => _overrides(MadeUpPerson.a()), (tester) {
    expect(find.text('What are you looking for today?'), findsOneWidget);
    expect(find.text('90 of 150 cardio points'), findsOneWidget);
    expect(find.byType(RunPlanCard), findsOneWidget);
    expect(find.text(WalkJog.stopCue), findsOneWidget);
    expect(find.text('Anything bothering you?'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  _renderState(
    'building',
    () => _overrides(
      MadeUpPerson.a(),
      build: const SessionBuilding(
        SessionRequest(words: 'something short at home, easy on the back'),
      ),
    ),
    (tester) {
      expect(find.text('Cancel'), findsOneWidget);
    },
  );

  _renderState(
    'failed',
    () => _overrides(
      MadeUpPerson.d(),
      build: const SessionBuildFailed(
        SessionRequest(words: 'something short at home'),
        'Could not reach the server. You may be offline.',
      ),
    ),
    (tester) {
      expect(find.text('something short at home'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    },
  );

  _renderState(
    'in_progress',
    () => _overrides(MadeUpPerson.a(), active: _openSession()),
    (tester) {
      expect(find.text('Session in progress'), findsOneWidget);
      expect(find.text('Back to session'), findsOneWidget);
      expect(find.textContaining('2 sets logged'), findsOneWidget);
      expect(find.byType(RunPlanCard), findsOneWidget);
      expect(find.text('What are you looking for today?'), findsNothing);
    },
  );

  _renderState(
    'paused_while_building',
    () => _overrides(
      MadeUpPerson.a(),
      active: _openSession().copyWith(isPaused: true, pausedAt: clock.now()),
      reference: _referenceForToday(),
      build: const SessionBuilding(SessionRequest(words: 'something else')),
    ),
    (tester) {
      expect(find.text('Session paused'), findsOneWidget);
      expect(find.text('Back to session'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.text('What are you looking for today?'), findsNothing);
    },
  );

  testWidgets('an open session shows even when the rest of Today cannot load, '
      'and opens from there', (tester) async {
    await showWorkoutsScreen(
      tester,
      overrides: [
        ..._overrides(MadeUpPerson.a(), active: _openSession()).skip(1),
        trainingHistoryProvider.overrideWith(
          (ref) async => throw StateError('made up'),
        ),
      ],
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        final container = ProviderScope.containerOf(
          tester.element(find.byType(TodayScreen)),
        );
        container.listen(sessionUIVisibilityProvider, (_, _) {});
        await tester.tap(find.text('Back to session'));
        await rendered.settle();
        expect(container.read(sessionUIVisibilityProvider), isTrue);
      },
    );
  }, tags: 'smoke');

  _renderState(
    'finished',
    () => _overrides(
      MadeUpPerson(sessions: [_finishedToday()]),
      reference: _referenceForToday(),
      now: clock.now(),
    ),
    (tester) {
      expect(find.text('Done for today'), findsOneWidget);
      expect(find.byType(RunPlanCard), findsOneWidget);
      expect(find.text('What are you looking for today?'), findsNothing);
      expect(find.text('Start'), findsNothing);
    },
  );

  _renderState('after_gap', () => _overrides(MadeUpPerson.c()), (tester) {
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.textContaining('10 weeks'), findsOneWidget);
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(
        (text.data ?? '').toLowerCase(),
        isNot(matches('fail|miss|behind|lapse|streak')),
      );
    }
  });

  testWidgets('only typed words can be submitted', (tester) async {
    await showWorkoutsScreen(
      tester,
      overrides: _overrides(MadeUpPerson.d()),
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        final buildButton = find.widgetWithText(FilledButton, 'Build session');
        final requestField = find.byType(TextField).first;
        bool canSubmit() =>
            tester.widget<FilledButton>(buildButton).onPressed != null;
        expect(canSubmit(), isFalse);
        await tester.enterText(requestField, '   \n ');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await rendered.settle();
        expect(canSubmit(), isFalse);
        expect(_RecordingBuild.submitted, isEmpty);

        await tester.enterText(requestField, ' shoulders ');
        await rendered.settle();
        await tester.tap(find.text('Home'));
        await rendered.settle();
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Home'))
              .showCheckmark,
          isFalse,
        );
        await rendered.capture('today_place_chosen_phone');
        await tester.tap(find.text('Build session'));
        await rendered.settle();
        expect(_RecordingBuild.submitted.single.words, 'shoulders');
        expect(_RecordingBuild.submitted.single.location?.id, 'home');
      },
    );
  });

  testWidgets('a sore spot from the latest check-in is shown', (tester) async {
    final person = MadeUpPerson.withSoreAnkle();
    await showWorkoutsScreen(
      tester,
      overrides: _overrides(person),
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        expect(find.textContaining('Left outer ankle'), findsOneWidget);
        expect(find.text('No run today'), findsOneWidget);
        expect(find.text(WalkJog.paceCue), findsNothing);
        await rendered.captureScrolled('today_sore_phone');
      },
    );
  });

  group('quick-dos after a morning check-in', () {
    final DateTime morning = DateTime(2026, 3, 10, 8);
    final DateTime lateMorning = DateTime(2026, 3, 10, 11);
    final usual = QuickDoDay(day: morning).quickDos;
    final checkIn = BodyCheckIn(
      id: 'morning',
      recordedAt: morning,
      words: 'neck is stiff and I slept badly',
      complaints: const [
        BodyComplaint(
          majorComponent: 'Neck',
          severityLevel: 4,
          notes: 'stiff on waking',
        ),
        BodyComplaint(majorComponent: 'Sleep', severityLevel: 5),
      ],
      quickDoSwaps: const [
        QuickDoSwap(
          slot: 1,
          move: QuickDo.neckSideStretch,
          reason: 'For your neck',
        ),
      ],
    );

    _renderState(
      'quick_dos',
      () => [
        ..._overrides(
          MadeUpPerson.a(),
          now: lateMorning,
          checkIns: [checkIn],
          marks: [
            QuickDoMark(
              id: usual.first.id,
              move: usual.first.move,
              doneAt: lateMorning,
            ),
          ],
        ),
      ],
      (tester) {
        expect(find.text('1 done'), findsOneWidget);
        expect(find.text(QuickDo.neckSideStretch.title), findsOneWidget);
        expect(
          find.text('For your neck, in place of ${usual[1].move.title}'),
          findsOneWidget,
        );
        expect(find.text('4/10'), findsOneWidget);
        expect(find.text('stiff on waking'), findsOneWidget);
      },
    );
  });
}

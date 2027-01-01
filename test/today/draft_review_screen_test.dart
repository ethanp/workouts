import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/library/today_workout_provider.dart';
import 'package:workouts/features/today/draft_review_provider.dart';
import 'package:workouts/features/today/draft_update.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/today_screen.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/providers/training_history_provider.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

WorkoutExercise _exercise(
  String name, {
  int sets = 2,
  int? reps,
  int? seconds,
  Weight? weight,
  int rest = 30,
  Sidedness sidedness = Sidedness.together,
  int warmups = 0,
}) => WorkoutExercise(
  id: name,
  name: name,
  modality: ExerciseModality.mobility,
  prescription: '$sets sets',
  targetSets: sets + warmups,
  restDuration: Duration(seconds: rest),
  sidedness: sidedness,
  cues: const ['Keep the chin level and breathe out as you move.'],
  plannedSets: [
    for (var set = 0; set < warmups; set++)
      const PlannedSet(type: PlannedSetType.warmup, reps: 8),
    for (var set = 0; set < sets; set++)
      PlannedSet(
        reps: reps,
        duration: seconds == null ? null : Duration(seconds: seconds),
        weight: weight,
      ),
  ],
);

WorkoutBlock _block(
  String title,
  int minutes,
  List<WorkoutExercise> exercises, {
  int rounds = 1,
}) => WorkoutBlock(
  id: title,
  type: WorkoutBlockType.strength,
  title: title,
  targetDuration: Duration(minutes: minutes),
  rounds: rounds,
  exercises: exercises,
);

final _neck = WorkoutTemplate(
  id: 'neck',
  name: 'Neck mobility',
  goal: 'Mobility',
  request: '10 mins neck mobility',
  blocks: [
    _block('Neck and shoulders', 10, [
      _exercise('Chin Retractions', reps: 8),
      _exercise(
        'Cervical Rotations',
        reps: 6,
        sidedness: Sidedness.oneSideAtATime,
      ),
      _exercise('Slow Shoulder Circles', reps: 10),
      _exercise('Box Breathing', sets: 1, seconds: 120, rest: 0),
    ]),
  ],
);

final _gym = WorkoutTemplate(
  id: 'gym',
  name: 'Squats, press and core',
  goal: 'Strength',
  request: 'a full session at the gym',
  blocks: [
    _block('Warm-up', 8, [
      _exercise('Serratus Wall Slides', reps: 10),
      _exercise(
        'Kettlebell Goblet Squat',
        reps: 8,
        weight: Weight.kilograms(16),
      ),
    ]),
    _block('Main lifts', 25, [
      _exercise(
        'Back Squat',
        sets: 3,
        reps: 5,
        weight: Weight.pounds(140),
        rest: 150,
        warmups: 2,
      ),
      _exercise(
        'Barbell Overhead Press',
        sets: 3,
        reps: 5,
        weight: Weight.pounds(45),
        rest: 120,
      ),
    ]),
    _block('Core circuit', 12, rounds: 3, [
      _exercise(
        'Kettlebell Suitcase Carry',
        sets: 1,
        seconds: 30,
        weight: Weight.kilograms(16),
        sidedness: Sidedness.oneSideAtATime,
      ),
      _exercise('Pilates Forearm Plank', sets: 1, seconds: 45),
      _exercise('Single-Leg Glute Bridge', sets: 1, reps: 10),
    ]),
  ],
);

class _NoSession() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => null;
}

class _Idle() extends SessionBuildNotifier {
  @override
  SessionBuild build() => const SessionBuildIdle();
}

class _Recording() extends DraftReviewNotifier {
  final List<String> swaps = [];
  final List<String> additions = [];

  @override
  Future<void> swap(
    DraftPosition position,
    String exerciseName,
    WorkoutExercise picked,
  ) async => swaps.add(
    '${position.block}.${position.exercise} $exerciseName > ${picked.name}',
  );

  @override
  Future<void> add(int blockIndex, WorkoutExercise picked) async =>
      additions.add('$blockIndex ${picked.name}');
}

/// Fails every change in words until told not to.
class _FailingOnce() extends DraftReviewNotifier {
  final List<String> asked = [];

  @override
  DraftReview build() => const DraftReview();

  @override
  Future<bool> rewrite(String words) async {
    asked.add(words);
    if (asked.length > 1) {
      state = const DraftReview();
      return true;
    }
    state = DraftReview(
      failure: DraftUpdateFailure(
        words: words,
        message: 'The coach could not make that change.',
      ),
    );
    return false;
  }
}

class _Reviewed(final DraftReview review) extends DraftReviewNotifier {
  @override
  DraftReview build() => review;
}

/// One draft state on the phone and then in a Mac window.
void _renderDraft(
  String state,
  WorkoutTemplate template, {
  DraftReview Function()? review,
  required String reason,
  bool isUpdating = false,
  required Future<void> Function(WidgetTester tester, ERenderedScreen rendered)
  expectations,
}) {
  testWidgets('the $state draft, on phone and Mac', (tester) async {
    final screens = {
      'phone': EScreenFixture.ethansIphone,
      'mac': EScreenFixture.macWindow(width: 1100, height: 800),
    };
    for (final MapEntry(key: device, value: screen) in screens.entries) {
      await showWorkoutsScreen(
        tester,
        screen: screen,
        overrides: _overrides(template, reason: reason, review: review?.call()),
        home: const EScaffoldShell(body: TodayScreen()),
        body: (rendered) async {
          // Start is on screen without scrolling. The phone pins it under the
          // plan; the Mac keeps it beside the plan.
          // While a change is under way its progress takes that place.
          final start = tester.getRect(
            find.text(isUpdating ? 'Cancel' : 'Start'),
          );
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(start.bottom, lessThanOrEqualTo(window.height));
          final firstRow = tester.getRect(
            find.text(template.blocks.first.exercises.first.name),
          );
          device == 'phone'
              ? expect(start.top, greaterThan(firstRow.bottom))
              : expect(start.right, lessThan(firstRow.left));
          await rendered.captureScrolled('draft_${state}_$device');
          await expectations(tester, rendered);
        },
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

List<Override> _overrides(
  WorkoutTemplate template, {
  String reason = '',
  DraftReview? review,
}) => [
  trainingHistoryProvider.overrideWith((ref) async => MadeUpPerson.a().history),
  activeSessionProvider.overrideWith(_NoSession.new),
  todayWorkoutReferenceProvider.overrideWith(
    (ref) => Stream.value(
      TodayWorkoutReference(
        dayKey: clock.now().dayKey,
        templateId: template.id,
        request: template.request!,
        reason: reason,
      ),
    ),
  ),
  workoutTemplatesProvider.overrideWith((ref) => Stream.value([template])),
  locationsProvider.overrideWith(
    (ref) => Stream.value(const [
      TrainingLocation(id: 'home', name: 'Home', equipment: 'mat'),
      TrainingLocation(id: 'gym', name: 'Gym', equipment: 'barbell'),
    ]),
  ),
  sessionBuildProvider.overrideWith(_Idle.new),
  runPlanProvider.overrideWith(
    (ref) async =>
        RunPlan.byFixedRules(MadeUpPerson.a().history, const SymptomLog()),
  ),
  if (review != null) draftReviewProvider.overrideWith(() => _Reviewed(review)),
];

void main() {
  _renderDraft(
    'neck',
    _neck,
    reason: 'You asked for ten minutes on your neck, so it stays there.',
    expectations: (tester, rendered) async {
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('Start over'), findsOneWidget);
      expect(find.text('45 of 150 cardio points'), findsNothing);
      expect(find.text('2 x 6 each side · rest 30 s'), findsOneWidget);
      expect(find.text('1 x 120 s'), findsOneWidget);
    },
  );

  _renderDraft(
    'gym',
    _gym,
    reason: 'A full gym day, built on the squat and press you were due.',
    expectations: (tester, rendered) async {
      expect(
        find.text('2 warm-up sets, then 3 x 5 @ 140 lb · rest 150 s'),
        findsOneWidget,
      );
      expect(
        find.text('Last time 135 lb x 5, three sets. Every rep went in.'),
        findsOneWidget,
      );
      expect(find.text('First time. Start with 45 lb.'), findsOneWidget);
      expect(find.text('Core circuit, 3 rounds'), findsOneWidget);
    },
  );

  final changed = SessionDraft(_neck).revised(
    [
      AdjustRow(2, ExercisePatch.fromJson({'reps': 8})),
      const RemoveRow(3),
      const AddRow(
        4,
        LlmExercise(
          name: 'thoracic rotation',
          prescription: '2 x 8',
          plannedSets: [PlannedSet(reps: 8), PlannedSet(reps: 8)],
          restSeconds: 30,
        ),
      ),
    ],
    context: WorkoutContext(
      request: const SessionRequest(words: 'swap the shoulder circles'),
      history: MadeUpPerson.d().history,
    ),
  );
  _renderDraft(
    'changed',
    changed.template,
    reason: 'You asked for ten minutes on your neck, so it stays there.',
    review: () => DraftReview(
      templateId: 'neck',
      marks: changed.marks,
      removed: changed.removed,
      canUndo: true,
    ),
    expectations: (tester, rendered) async {
      expect(find.text('Removed: Slow Shoulder Circles'), findsOneWidget);
      expect(find.text('Slow Shoulder Circles'), findsNothing);
      expect(find.text('2 x 8 each side · rest 30 s'), findsOneWidget);
      expect(find.text('Changed'), findsOneWidget);
      expect(find.text('Thoracic Rotation'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
    },
  );

  _renderDraft(
    'answered',
    changed.template,
    reason: 'More room for your shoulders, still ten easy minutes.',
    review: () => DraftReview(
      templateId: 'neck',
      marks: changed.marks,
      removed: changed.removed,
      canUndo: true,
      reason: 'More room for your shoulders, still ten easy minutes.',
    ),
    expectations: (tester, rendered) async {
      // Said once, beside Undo.
      expect(find.textContaining('More room'), findsOneWidget);
    },
  );

  const words =
      "I'd like to focus less on strength and more on mobility, "
      'coordination, and balance.';
  _renderDraft(
    'changing',
    _neck,
    isUpdating: true,
    reason: 'You asked for ten minutes on your neck, so it stays there.',
    review: () => DraftReview(
      templateId: 'neck',
      update: DraftUpdate(
        words: words,
        startedAt: clock.now().subtract(const Duration(seconds: 6)),
        step: DraftUpdateStep.changing,
        preview: changed,
        positionUnderway: const DraftPosition(0, 0),
      ),
    ),
    expectations: (tester, rendered) async {
      expect(find.text('3 changes so far'), findsOneWidget);
      expect(find.text('Changing'), findsOneWidget);
      expect(find.text('Thoracic Rotation'), findsOneWidget);
      await tester.tap(find.text('Box Breathing'), warnIfMissed: false);
      await rendered.settle();
      expect(find.text('Swap'), findsNothing);
    },
  );

  _renderDraft(
    'reading',
    _neck,
    isUpdating: true,
    reason: 'You asked for ten minutes on your neck, so it stays there.',
    review: () => DraftReview(
      update: DraftUpdate(words: words, startedAt: clock.now()),
    ),
    expectations: (tester, rendered) async {
      expect(find.text('Reading your request'), findsOneWidget);
      expect(find.text('Change'), findsNothing);
    },
  );

  _renderDraft(
    'update_failed',
    _neck,
    reason: 'You asked for ten minutes on your neck, so it stays there.',
    review: () => const DraftReview(
      failure: DraftUpdateFailure(
        words: 'make the breathing 3 minutes',
        message: 'Could not reach the server. You may be offline.',
      ),
    ),
    expectations: (tester, rendered) async {
      expect(find.textContaining('Could not reach'), findsOneWidget);
    },
  );

  _renderDraft(
    'sheet',
    _gym,
    reason: 'A full gym day, built on the squat and press you were due.',
    expectations: (tester, rendered) async {
      await tester.tap(find.text('Kettlebell Goblet Squat'));
      await rendered.settle();
      expect(find.text('Swap'), findsOneWidget);
      expect(find.text('Weight, kg'), findsOneWidget);
      expect(find.textContaining('breathe out'), findsOneWidget);
      await rendered.capture(
        'draft_sheet_open_${tester.view.physicalSize.width.round()}',
      );
    },
  );

  testWidgets('a change is sent from the sheet, and a failure reopens it', (
    tester,
  ) async {
    final review = _FailingOnce();
    await showWorkoutsScreen(
      tester,
      overrides: [
        ..._overrides(_neck),
        draftReviewProvider.overrideWith(() => review),
      ],
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        await tester.tap(find.text('Change'));
        await rendered.settle();
        final update = find.widgetWithText(FilledButton, 'Update plan');
        expect(tester.widget<FilledButton>(update).onPressed, isNull);
        // An empty box sends nothing, by keyboard either.
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await rendered.settle();
        expect(update, findsOneWidget);

        await tester.enterText(find.byType(TextField), 'more balance');
        // The keyboard covers the lower part of a phone.
        tester.view.viewInsets = FakeViewPadding(
          bottom: 336 * tester.view.devicePixelRatio,
        );
        await rendered.settle();
        await rendered.capture('draft_change_typing_phone');
        expect(
          tester.getRect(update).bottom,
          lessThanOrEqualTo(
            tester.view.physicalSize.height / tester.view.devicePixelRatio -
                336,
          ),
        );
        // Closing keeps the words.
        await tester.tap(find.text('Close'));
        tester.view.resetViewInsets();
        await rendered.settle();
        expect(review.asked, isEmpty);
        await tester.tap(find.text('Change'));
        await rendered.settle();
        expect(find.text('more balance'), findsOneWidget);

        await tester.testTextInput.receiveAction(TextInputAction.send);
        await rendered.settle();
        expect(review.asked, ['more balance']);
        expect(find.text('Change this plan'), findsOneWidget);
        expect(find.text('more balance'), findsOneWidget);
        await rendered.capture('draft_change_failed_phone');

        await tester.tap(find.text('Try again'));
        await rendered.settle();
        expect(review.asked, ['more balance', 'more balance']);
        expect(find.text('Change this plan'), findsNothing);
        await tester.tap(find.text('Change'));
        await rendered.settle();
        expect(find.text('more balance'), findsNothing);
      },
    );
  });

  testWidgets('start over opens the original request and only that', (
    tester,
  ) async {
    await showWorkoutsScreen(
      tester,
      overrides: _overrides(_neck),
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        await tester.tap(find.byTooltip('Start over'));
        await rendered.settle();
        expect(find.text('10 mins neck mobility'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Start'), findsNothing);
        expect(find.byTooltip('Start over'), findsNothing);
        await rendered.capture('draft_start_over_phone');
        await tester.tap(find.text('Back to plan'));
        await rendered.settle();
        expect(find.text('Start'), findsOneWidget);
      },
    );
  });

  testWidgets('Swap and Add exercise bring back what the picker returns', (
    tester,
  ) async {
    final recorded = _Recording();
    const picked = WorkoutExercise(
      id: 'bird-dog',
      name: 'Bird Dog',
      modality: ExerciseModality.reps,
      prescription: '',
      targetSets: 1,
    );
    await showWorkoutsScreen(
      tester,
      overrides: [
        ..._overrides(_neck),
        draftReviewProvider.overrideWith(() => recorded),
        allExercisesProvider.overrideWith((ref) async => [picked]),
      ],
      home: const EScaffoldShell(body: TodayScreen()),
      body: (rendered) async {
        await tester.tap(find.text('Cervical Rotations'));
        await rendered.settle();
        await tester.tap(find.text('Swap'));
        await rendered.settle();
        expect(find.text('Replace Cervical Rotations'), findsOneWidget);
        await tester.tap(find.text('Bird Dog'));
        await rendered.settle();
        expect(recorded.swaps, ['0.1 Cervical Rotations > Bird Dog']);

        await tester.tap(find.text('Add exercise'));
        await rendered.settle();
        await tester.tap(find.text('Bird Dog'));
        await rendered.settle();
        expect(recorded.additions, ['0 Bird Dog']);
      },
    );
  });
}

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/exercise_card_content.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/log_set_button.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

const _workingSet = PlannedSet(reps: 5);
const _exercise = WorkoutExercise(
  id: 'exercise',
  name: 'Slow neck rotations',
  modality: ExerciseModality.reps,
  prescription: '5 each side',
  plannedSets: [_workingSet],
  sidedness: Sidedness.oneSideAtATime,
);
const _block = SessionBlock(
  id: 'block',
  sessionId: 'session',
  type: WorkoutBlockType.mobility,
  blockIndex: 0,
  exercises: [_exercise],
  logs: [],
  targetDuration: Duration(minutes: 2),
);

void main() {
  testWidgets('logging sides and extra sets keeps the card its size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const first = 'Set 1 · Side 1 · Working';
    final Finder logButton = find.byType(LogSetButton);

    await tester.pumpWidget(_workout([]));
    final double belowCard = tester
        .getTopLeft(find.text('Following exercise'))
        .dy;
    final double firstSlot = tester.getTopLeft(find.text(first)).dy;
    expect(find.byTooltip('Next'), findsOneWidget);
    expect(find.byTooltip('Logged'), findsNothing);
    _expectFullText(tester, 'Log side 1, 5 reps');
    late double afterLastPlannedSet;

    for (var logged = 1; logged <= 3; logged++) {
      await tester.pumpWidget(
        _workout([
          for (var index = 0; index < logged; index++)
            SessionSetLog(
              id: 'log-$index',
              sessionBlockId: _block.id,
              exerciseId: _exercise.id,
              setIndex: index,
              reps: 5,
            ),
        ]),
      );
      expect(tester.getTopLeft(find.text(first)).dy, firstSlot);
      expect(tester.getTopLeft(find.text('Following exercise')).dy, belowCard);
      final double logButtonTop = tester.getTopLeft(logButton).dy;
      if (logged == 1) {
        _expectFullText(tester, 'Log side 2, 5 reps');
        afterLastPlannedSet = logButtonTop;
      }
      expect(logButtonTop, afterLastPlannedSet);
      expect(find.text('Undo'), findsOneWidget);
    }

    expect(find.byTooltip('Logged'), findsNWidgets(2));
    expect(find.text('Log extra set, side 2, 5 reps'), findsOneWidget);
    await tester.tap(find.text('1 extra'));
    await tester.pumpAndSettle();
    expect(find.text('Extra 1 · Side 1'), findsOneWidget);
  });

  testWidgets('an alternating exercise is logged once a set', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const deadBug = WorkoutExercise(
      id: 'exercise',
      name: 'Dead Bug',
      modality: ExerciseModality.reps,
      prescription: '',
      plannedSets: [_workingSet],
      sidedness: Sidedness.alternating,
    );

    await tester.pumpWidget(_workout([], exercise: deadBug));
    expect(deadBug.prescriptionLabel, '1 x 5 reps each side, alternating');
    expect(find.text('Set 1 · Working'), findsOneWidget);
    expect(find.textContaining('Side 2'), findsNothing);
    _expectFullText(tester, 'Log 5 reps');
  });
}

void _expectFullText(WidgetTester tester, String label) {
  final Finder richText = find.descendant(
    of: find.text(label),
    matching: find.byType(RichText),
  );
  expect(
    tester.renderObject<RenderParagraph>(richText).didExceedMaxLines,
    isFalse,
  );
}

Widget _workout(
  List<SessionSetLog> logs, {
  WorkoutExercise exercise = _exercise,
}) => ProviderScope(
  child: MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          ExerciseCardContent(
            timerIdentity: const TimerIdentity(
              sessionId: 'session',
              blockId: 'block',
              exerciseId: 'exercise',
            ),
            planContext: ExerciseSetPlanContext(
              block: _block.copyWith(logs: logs),
              exercise: exercise,
            ),
            isNextRecommended: false,
            currentSetInput: const SetLogInput(reps: 5),
            onCurrentSetChanged: (_) {},
            onLogSet: () {},
            onUnlogSet: logs.isEmpty ? null : () {},
            onTimerCompleted: () async {},
          ),
          const Text('Following exercise'),
        ],
      ),
    ),
  ),
);

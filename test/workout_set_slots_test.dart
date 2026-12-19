import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/exercise_card_content.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

const _workingSet = PlannedSet(reps: 5);
const _exercise = WorkoutExercise(
  id: 'exercise',
  name: 'Slow neck rotations',
  modality: ExerciseModality.reps,
  prescription: '5 each side',
  plannedSets: [_workingSet],
  isUnilateral: true,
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
  testWidgets('planned sides and extra sets log without shifting the card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const first = 'Set 1 · Side 1 · Working';
    const second = 'Set 1 · Side 2 · Working';

    await tester.pumpWidget(_workout([]));
    final double belowCard = tester
        .getTopLeft(find.text('Following exercise'))
        .dy;
    final double firstSlot = tester.getTopLeft(find.text(first)).dy;
    final double secondSlot = tester.getTopLeft(find.text(second)).dy;
    expect(find.byTooltip('Next'), findsOneWidget);
    expect(find.byTooltip('Logged'), findsNothing);
    _expectFullText(tester, 'Planned 5 reps');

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
      expect(tester.getTopLeft(find.text(second)).dy, secondSlot);
      expect(tester.getTopLeft(find.text('Following exercise')).dy, belowCard);
      if (logged == 1) {
        _expectFullText(tester, 'Current set · Side 2 of 2');
      }
    }

    expect(find.byTooltip('Logged'), findsNWidgets(2));
    expect(find.text('Extra set · Side 2 of 2'), findsOneWidget);
    await tester.tap(find.text('1 extra'));
    await tester.pumpAndSettle();
    expect(find.text('Extra 1 · Side 1'), findsOneWidget);
  });

  test('the first logged side locks the whole set against warmup changes', () {
    const warmup = PlannedSet(type: PlannedSetType.warmup, reps: 3);
    final WarmupSets warmups = WarmupSets(
      plannedSets: const [warmup, _workingSet],
      exercise: _exercise,
      loggedSetCount: 1,
    );
    expect(warmups.canRemove, isFalse);
    expect(warmups.withOneAdded().first, warmup);
    expect(warmups.withOneAdded()[1].isWarmup, isTrue);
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

Widget _workout(List<SessionSetLog> logs) => ProviderScope(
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
              exercise: _exercise,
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

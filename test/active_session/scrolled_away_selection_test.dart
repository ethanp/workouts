import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/session_detail/session_detail_screen.dart';
import 'package:workouts/features/active_session/session_notes_provider.dart';
import 'package:workouts/features/history/history_provider.dart';
import 'package:workouts/features/library/template_detail_screen.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';

final _exercises = [
  for (var index = 0; index < 40; index++)
    WorkoutExercise(
      id: 'exercise-$index',
      name: 'Exercise $index',
      modality: ExerciseModality.reps,
      prescription: '',
    ),
];

/// Selects [selected], scrolls it far out of view, then long-press drags on
/// [thenPressed].
Future<void> _selectAgainAfterScrollingAway(
  WidgetTester tester, {
  required Finder selected,
  required Finder thenPressed,
}) async {
  await tester.longPress(selected);
  await tester.pump();
  tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .jumpTo(900);
  await tester.pumpAndSettle();

  final gesture = await tester.startGesture(tester.getCenter(thenPressed));
  await tester.pump(const Duration(seconds: 1));
  await gesture.moveBy(const Offset(40, 40));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.up();
  await tester.pump();

  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('selecting on a template after scrolling past a selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          templateByIdProvider('template').overrideWithValue(
            WorkoutTemplate(
              id: 'template',
              name: 'Push day',
              goal: 'Build the chest',
              blocks: [
                WorkoutBlock(
                  id: 'block',
                  type: WorkoutBlockType.strength,
                  title: 'Presses',
                  targetDuration: const Duration(minutes: 30),
                  exercises: _exercises,
                ),
              ],
            ),
          ),
          activeSessionProvider.overrideWith(_NoActiveSession.new),
        ],
        child: const MaterialApp(
          home: TemplateDetailScreen(templateId: 'template'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _selectAgainAfterScrollingAway(
      tester,
      selected: find.text('Build the chest'),
      thenPressed: find.text('Exercise 25'),
    );
  });

  testWidgets('selecting on a past session after scrolling past a selection', (
    tester,
  ) async {
    final session = Session(
      id: 'session',
      templateId: 'template',
      startedAt: DateTime(2026, 3, 2, 9),
      completedAt: DateTime(2026, 3, 2, 10),
      blocks: [
        for (var blockIndex = 0; blockIndex < 20; blockIndex++)
          SessionBlock(
            id: 'block-$blockIndex',
            sessionId: 'session',
            type: WorkoutBlockType.strength,
            blockIndex: blockIndex,
            exercises: const [],
            logs: const [],
            targetDuration: const Duration(minutes: 5),
          ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          templatesMapProvider.overrideWith((ref) async => {}),
          sessionNotesStreamProvider('session')
              .overrideWith((ref) => Stream.value(const [])),
          heartRateSamplesStreamProvider('session')
              .overrideWith((ref) => Stream.value(const [])),
          sessionByIdProvider('session')
              .overrideWith((ref) => Stream.value(session)),
        ],
        child: MaterialApp(home: SessionDetailScreen(session: session)),
      ),
    );
    await tester.pumpAndSettle();

    await _selectAgainAfterScrollingAway(
      tester,
      selected: find.text('Summary'),
      thenPressed: find.text('Block 14: Strength'),
    );
  });
}

class _NoActiveSession() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => null;
}

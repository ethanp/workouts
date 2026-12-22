import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/models/workout_exercise.dart';

void main() {
  WorkoutExercise exerciseNamed(String name) => WorkoutExercise(
    id: name,
    name: name,
    modality: ExerciseModality.reps,
    prescription: '',
  );
  const libraryNames = [
    'Chest Press Machine',
    'Barbell Bench Press',
    'Dumbbell Chest Fly',
    'Barbell Back Squat',
    'Chest-supported Row Machine',
    'Easy Walk',
  ];

  Future<void> pumpPickerReplacing(WidgetTester tester, String name) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [isOfflineProvider.overrideWithValue(true)],
          child: MaterialApp(
            home: Scaffold(
              body: ReplaceExercisePickerBody(
                originalExercise: exerciseNamed(name),
                excludeIds: const {},
                libraryExercises: libraryNames.map(exerciseNamed).toList(),
              ),
            ),
          ),
        ),
      );

  void expectListed(Set<String> expectedNames) => expect({
    for (final name in libraryNames)
      if (find.text(name).evaluate().isNotEmpty) name,
  }, expectedNames);

  testWidgets('opens on the replaced exercise\'s muscle group', (tester) async {
    await pumpPickerReplacing(tester, 'Chest Press Machine');
    expectListed({'Barbell Bench Press', 'Dumbbell Chest Fly'});
  });

  testWidgets('an exercise with no muscle group opens on Other', (
    tester,
  ) async {
    await pumpPickerReplacing(tester, 'Sauna');
    expectListed({'Easy Walk'});
  });

  testWidgets('typing narrows within the group, in any word order', (
    tester,
  ) async {
    await pumpPickerReplacing(tester, 'Chest Press Machine');
    await tester.enterText(find.byType(TextField), 'press bar ');
    await tester.pump();
    expectListed({'Barbell Bench Press'});

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expectListed({'Barbell Bench Press', 'Dumbbell Chest Fly'});
  });

  testWidgets('a match in another group is one tap away', (tester) async {
    await pumpPickerReplacing(tester, 'Chest Press Machine');
    await tester.enterText(find.byType(TextField), 'squat');
    await tester.pump();
    expectListed({});

    await tester.tap(find.text('Show 1 in all groups'));
    await tester.pump();
    expectListed({'Barbell Back Squat'});
  });

  testWidgets('All lists every other exercise', (tester) async {
    await pumpPickerReplacing(tester, 'Chest Press Machine');
    await tester.tap(find.text('All'));
    await tester.pump();
    expectListed({...libraryNames}..remove('Chest Press Machine'));
  });
}

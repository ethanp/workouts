import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_exercise.dart';

void main() {
  const Map<String, MuscleGroup?> library = {
    'Chest Press Machine': MuscleGroup.chest,
    'Barbell Bench Press': MuscleGroup.chest,
    'Dumbbell Chest Fly': MuscleGroup.chest,
    'Barbell Back Squat': MuscleGroup.legs,
    'Chest-supported Row Machine': MuscleGroup.back,
    'Easy Walk': MuscleGroup.other,
    'Unclassified Move': null,
  };
  final Iterable<String> libraryNames = library.keys;
  WorkoutExercise exerciseNamed(String name, [MuscleGroup? muscleGroup]) =>
      WorkoutExercise(
        id: name,
        name: name,
        modality: ExerciseModality.reps,
        prescription: '',
        muscleGroup: muscleGroup ?? library[name],
      );

  Future<void> pumpPickerReplacing(
    WidgetTester tester,
    String name, [
    MuscleGroup? muscleGroup,
  ]) => tester.pumpWidget(
    ProviderScope(
      overrides: [isOfflineProvider.overrideWithValue(true)],
      child: MaterialApp(
        home: Scaffold(
          body: ReplaceExercisePickerBody(
            originalExercise: exerciseNamed(name, muscleGroup),
            excludeIds: const {},
            libraryExercises: [
              for (final name in libraryNames) exerciseNamed(name),
            ],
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

  testWidgets('an unclassified exercise opens on everything', (tester) async {
    await pumpPickerReplacing(tester, 'Unclassified Move');
    expectListed({...libraryNames}..remove('Unclassified Move'));
  });

  testWidgets('cardio and breathing open on Other', (tester) async {
    await pumpPickerReplacing(tester, 'Sauna', MuscleGroup.other);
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

import 'dart:async';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

void main() {
  testWidgets('a local data change does not reset the scroll position', (
    tester,
  ) async {
    final exerciseRevisions = StreamController<int>();
    addTearDown(exerciseRevisions.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isOfflineProvider.overrideWithValue(true),
          localTableRevisionProvider('exercises')
              .overrideWith((ref) => exerciseRevisions.stream),
          templateRepositoryPowerSyncProvider.overrideWithValue(
            _SlowLibraryRepository(),
          ),
        ],
        child: const MaterialApp(
          home: ReplaceExercisePickerScreen(
            originalExercise: WorkoutExercise(
              id: 'original',
              name: 'Chest Press Machine',
              modality: ExerciseModality.reps,
              prescription: '',
            ),
            excludeIds: {},
          ),
        ),
      ),
    );
    exerciseRevisions.add(0);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    double scrollOffset() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;
    final double scrolledTo = scrollOffset();
    expect(scrolledTo, greaterThan(0));

    exerciseRevisions.add(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(scrollOffset(), scrolledTo);
    await tester.pumpAndSettle();
    expect(scrollOffset(), scrolledTo);
  });
}

class _SlowLibraryRepository()
    extends Fake
    implements TemplateRepositoryPowerSync {
  @override
  Future<List<WorkoutExercise>> fetchExercises() => Future.delayed(
    const Duration(milliseconds: 50),
    () => [
      for (var index = 0; index < 40; index++)
        WorkoutExercise(
          id: 'exercise-$index',
          name: 'Chest Exercise $index',
          modality: ExerciseModality.reps,
          prescription: '',
        ),
    ],
  );
}

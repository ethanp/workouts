import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/exercise_card_menu_button.dart';
import 'package:workouts/models/workout_exercise.dart';

import '../support/rendered_screen.dart';
import 'program_test_app.dart';

void main() {
  final screens = {
    'phone': EScreenFixture.ethansIphone,
    'mac': EScreenFixture.macWindow(width: 1100, height: 800),
  };
  for (final MapEntry(key: window, value: screen) in screens.entries) {
    for (final (String name, WorkoutExercise exercise, String? sentence) in [
      (
        'explained',
        explainedExercise,
        'Looks after leg strength, core and hips.',
      ),
      ('unexplained', unexplainedExercise, null),
    ]) {
      testWidgets('menu of an $name exercise on the $window', (tester) async {
        await RenderedScreen.show(
          tester,
          screen: screen,
          home: EScaffoldShell(
            body: Scaffold(
              body: Center(
                child: ExerciseCardMenuButton(
                  exercise: exercise,
                  onExerciseHistoryRequested: () {},
                  onExerciseSwapRequested: () {},
                ),
              ),
            ),
          ),
          overrides: [isOfflineProvider.overrideWithValue(false)],
          body: (rendered) async {
            await tester.tap(find.byTooltip('Exercise actions'));
            await rendered.settle();
            expect(find.text(exercise.name), findsOneWidget);
            expect(
              find.textContaining('Looks after'),
              sentence == null ? findsNothing : findsOneWidget,
            );
            if (sentence != null) expect(find.text(sentence), findsOneWidget);
            await rendered.capture('${window}_exercise_menu_$name');
          },
        );
      });
    }
  }
}

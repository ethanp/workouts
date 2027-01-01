import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/running/run_in_apple_workout.dart';
import 'package:workouts/features/today/run_plan_card.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/services/apple_workout_app.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

/// Answers as the iPhone does: an offer counts only once access is allowed.
class _StandInForAppleWorkout(var AppleWorkoutAccess access)
    implements AppleWorkoutApp {
  final List<WalkJog?> offered = [];

  @override
  Future<AppleWorkoutAccess> offerRun(WalkJog? walkJog) async {
    if (access == AppleWorkoutAccess.allowed) offered.add(walkJog);
    return access;
  }

  @override
  Future<AppleWorkoutAccess> requestAccess() async =>
      access = AppleWorkoutAccess.allowed;
}

class _HistoryToday() extends Notifier<TrainingHistory> {
  @override
  TrainingHistory build() => _history();

  void replaceWith(TrainingHistory history) => state = history;
}

final _historyTodayProvider = NotifierProvider<_HistoryToday, TrainingHistory>(
  _HistoryToday.new,
);

TrainingHistory _history({int daysLater = 0, bool soreAnkle = false}) =>
    TrainingHistory(
      sessions: const [],
      checkIns: soreAnkle
          ? MadeUpPerson.withSoreAnkle().history.checkIns
          : const <BodyCheckIn>[],
      now: MadeUpPerson.now.shiftedByDays(daysLater),
    );

RunPlan _planFor(TrainingHistory history) =>
    RunPlan.byFixedRules(history, const SymptomLog());

void main() {
  test('each day’s run is offered once, and taken out on a day without '
      'one', () async {
    final appleWorkout = _StandInForAppleWorkout(AppleWorkoutAccess.allowed);
    final container = ProviderContainer.test(
      overrides: [
        appleWorkoutAppProvider.overrideWithValue(appleWorkout),
        runPlanProvider.overrideWith(
          (ref) async => _planFor(ref.watch(_historyTodayProvider)),
        ),
        currentTimeProvider.overrideWith(
          (ref) =>
              () => ref.read(_historyTodayProvider).now,
        ),
      ],
    );
    container.listen(runInAppleWorkoutProvider, (_, _) {});
    Future<void> show(TrainingHistory history) async {
      container.read(_historyTodayProvider.notifier).replaceWith(history);
      await container.pump();
      await container.read(runPlanProvider.future);
      await container.pump();
    }

    await show(_history());
    await show(_history());
    expect(appleWorkout.offered, [WalkJog.steps.first]);
    await show(_history(daysLater: 1));
    expect(appleWorkout.offered, hasLength(2));
    await show(_history(daysLater: 1, soreAnkle: true));
    expect(appleWorkout.offered.last, isNull);
    expect(appleWorkout.offered, hasLength(3));
  });

  for (final access in AppleWorkoutAccess.values) {
    testWidgets('the card when access is ${access.name}', (tester) async {
      final appleWorkout = _StandInForAppleWorkout(access);
      final allow = find.text('Put runs in Apple’s Workout app');
      final ready = find.textContaining('Ready in Apple’s Workout app');
      await showWorkoutsScreen(
        tester,
        overrides: [
          appleWorkoutAppProvider.overrideWithValue(appleWorkout),
          runPlanProvider.overrideWith((ref) async => _planFor(_history())),
          currentTimeProvider.overrideWithValue(() => _history().now),
        ],
        home: EScaffoldShell(
          body: Align(
            alignment: Alignment.topCenter,
            child: RunPlanCard(_planFor(_history())),
          ),
        ),
        body: (rendered) async {
          await rendered.capture('run_card_${access.name}');
          expect(
            ready,
            access == AppleWorkoutAccess.allowed
                ? findsOneWidget
                : findsNothing,
          );
          expect(
            find.textContaining('not allowed to add runs'),
            access == AppleWorkoutAccess.denied ? findsOneWidget : findsNothing,
          );
          if (access != AppleWorkoutAccess.notAsked) {
            expect(allow, findsNothing);
            return;
          }
          await tester.tap(allow);
          await rendered.settle();
          expect(ready, findsOneWidget);
          expect(appleWorkout.offered, [WalkJog.steps.first]);
        },
      );
    });
  }
}

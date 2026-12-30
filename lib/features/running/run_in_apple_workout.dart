import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/apple_workout_app.dart';

const _logger = ELogger('RunInAppleWorkout');

final runInAppleWorkoutProvider =
    NotifierProvider<RunInAppleWorkout, AppleWorkoutAccess?>(
      RunInAppleWorkout.new,
    );

/// While listened to, keeps today's walk-jog in Apple's Workout app on the
/// Watch and takes it out when the plan says not to run. The state is null
/// until the iPhone has answered.
class RunInAppleWorkout() extends Notifier<AppleWorkoutAccess?> {
  String? _offeredDay;
  WalkJog? _offeredWalkJog;

  @override
  AppleWorkoutAccess? build() {
    ref.listen(trainingHistoryProvider, (_, next) {
      final history = next.value;
      if (history == null) return;
      final walkJog = switch (history.runPlan) {
        WalkJogToday(:final walkJog) => walkJog,
        RunAnotherDay() => null,
      };
      if (history.now.dayKey == _offeredDay && walkJog == _offeredWalkJog) {
        return;
      }
      _offeredDay = history.now.dayKey;
      _offeredWalkJog = walkJog;
      unawaited(_ask((appleWorkout) => appleWorkout.offerRun(walkJog)));
    }, fireImmediately: true);
    return null;
  }

  Future<void> allow() async {
    await _ask((appleWorkout) => appleWorkout.requestAccess());
    if (state != AppleWorkoutAccess.allowed) return;
    await _ask((appleWorkout) => appleWorkout.offerRun(_offeredWalkJog));
  }

  Future<void> _ask(
    Future<AppleWorkoutAccess> Function(AppleWorkoutApp appleWorkout) question,
  ) async {
    try {
      final access = await question(ref.read(appleWorkoutAppProvider));
      if (ref.mounted) state = access;
    } on PlatformException catch (error) {
      _logger.warn('Apple’s Workout app did not answer: ${error.message}');
    }
  }
}

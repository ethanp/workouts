import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/balance/run_plan.dart';

/// Whether this app may put runs in Apple's Workout app on the Watch.
enum AppleWorkoutAccess() { allowed, notAsked, denied, unavailable }

final appleWorkoutAppProvider = Provider<AppleWorkoutApp>(
  (_) => const AppleWorkoutApp(),
);

/// Apple's Workout app on the Watch, reached from the iPhone. Elsewhere it is
/// unavailable. `AppleWorkoutApp.swift` answers, so the two change together.
class const AppleWorkoutApp() {
  static const _channel = MethodChannel('com.workouts/apple_workout_app');

  /// Offers [walkJog] for today in place of the run offered before, or no run
  /// when null. Does nothing unless the answer is [AppleWorkoutAccess.allowed].
  Future<AppleWorkoutAccess> offerRun(WalkJog? walkJog) => _ask(
    'offerRun',
    walkJog == null
        ? null
        : {
            'title': walkJog.label,
            'openingWalkSeconds': WalkJog.openingWalkSeconds,
            'rounds': walkJog.rounds,
            'jogSeconds': walkJog.jogSeconds,
            'walkSeconds': walkJog.walkSeconds,
            'closingWalkSeconds': WalkJog.closingWalkSeconds,
          },
  );

  /// Shows the system prompt the first time only.
  Future<AppleWorkoutAccess> requestAccess() => _ask('requestAccess');

  Future<AppleWorkoutAccess> _ask(String method, [Object? arguments]) async {
    if (!Platform.isIOS) return AppleWorkoutAccess.unavailable;
    final accessName = await _channel.invokeMethod<String>(method, arguments);
    return AppleWorkoutAccess.values.byName(accessName!);
  }
}

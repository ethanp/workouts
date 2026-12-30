import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:workouts/services/watch_command.dart';

class const WatchConnectivityBridge() {
  static const EventChannel _connectivityChannel = EventChannel(
    'com.workouts/watch_connectivity',
  );

  static const EventChannel _commandChannel = EventChannel(
    'com.workouts/watch_commands',
  );

  static const MethodChannel _workoutChannel = MethodChannel(
    'com.workouts/watch_workout',
  );

  Stream<bool> connectionStream() {
    if (!Platform.isIOS) return Stream.value(false);

    final controller = StreamController<bool>.broadcast();
    controller.add(false);

    final subscription = _connectivityChannel
        .receiveBroadcastStream()
        .map((event) => event is bool ? event : false)
        .listen(controller.add, onError: (_) => controller.add(false));

    controller.onCancel = () async {
      await subscription.cancel();
      await controller.close();
    };

    return controller.stream;
  }

  /// Sets marked on the Watch while this app was not running come first.
  Stream<WatchCommand> commandStream() {
    if (!Platform.isIOS) return const Stream.empty();

    return _commandChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => WatchCommand.tryFromMessage(event as Map))
        .where((command) => command != null)
        .cast<WatchCommand>();
  }

  Future<void> startWatchWorkout({
    required String sessionId,
    double samplingIntervalSeconds = 5.0,
  }) async {
    if (!Platform.isIOS) return;
    await _workoutChannel.invokeMethod('startWorkout', {
      'sessionId': sessionId,
      'samplingIntervalSeconds': samplingIntervalSeconds,
    });
  }

  /// Replaces what the Watch shows about the session; null clears it. The
  /// Watch pauses and resumes its recording to match. The latest one reaches a Watch that is out of range once it is back.
  Future<void> showSessionOnWatch(String? sessionJson) async {
    if (!Platform.isIOS) return;
    await _workoutChannel.invokeMethod('showSession', {'session': sessionJson});
  }

  Future<void> stopWatchWorkout() async {
    if (!Platform.isIOS) return;
    await _workoutChannel.invokeMethod('stopWorkout');
  }
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/today_workout.dart';
import 'package:workouts/models/workout_template.dart';

part 'today_workout_provider.g.dart';

@riverpod
Stream<WorkoutTemplate?> todayWorkout(Ref ref) async* {
  if (!Platform.isMacOS) {
    yield null;
    return;
  }

  const channel = MethodChannel('me.ethanp.workouts/today');
  final String? inboxPath = await channel.invokeMethod<String>('inboxPath');
  if (inboxPath == null) throw StateError('Couldn’t resolve the workout inbox');
  final file = File(inboxPath);
  yield* Stream<void>.periodic(const Duration(seconds: 2))
      .startImmediately()
      .asyncMap((_) async {
        final String localDate = DateTime.now().toIso8601String().substring(
          0,
          10,
        );
        try {
          return (localDate, await file.readAsString());
        } on PathNotFoundException {
          return (localDate, null);
        }
      })
      .distinct()
      .map(
        (snapshot) => TodayWorkout.decode(snapshot.$2, localDate: snapshot.$1),
      );
}

extension on Stream<void> {
  Stream<void> startImmediately() async* {
    yield null;
    yield* this;
  }
}

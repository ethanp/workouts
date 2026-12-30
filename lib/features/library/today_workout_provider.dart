import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

part 'today_workout_provider.g.dart';

/// The template chosen as today's workout, synced across devices.
@riverpod
Stream<TodayWorkoutReference?> todayWorkoutReference(Ref ref) =>
    ref.watch(templateRepositoryPowerSyncProvider).watchTodaysWorkout();

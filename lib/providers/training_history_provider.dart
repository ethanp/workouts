import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/history/history_provider.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
import 'package:workouts/services/repositories/movement_self_checks_repository.dart';

part 'training_history_provider.g.dart';

/// Everything recorded so far, as of the moment any of it last changed.
/// Loading until every part has loaded, so nothing reads as "no history yet"
/// while it is still on its way.
@riverpod
Future<TrainingHistory> trainingHistory(Ref ref) async {
  final now = ref.watch(currentTimeProvider)();
  final rollover = Timer(
    now.startOfDay.shiftedByDays(1).difference(now),
    () => ref.invalidateSelf(),
  );
  ref.onDispose(rollover.cancel);
  final observations = ref.watch(freedomObservationsProvider.future);
  final sessions = ref.watch(sessionHistoryProvider.future);
  final cardioWorkouts = ref.watch(cardioWorkoutsProvider.future);
  final checkIns = ref.watch(bodyCheckInsProvider.future);
  final selfChecks = ref.watch(movementSelfChecksProvider.future);
  final goals = ref.watch(activeGoalsStreamProvider.future);
  return TrainingHistory(
    sessions: await sessions,
    cardioWorkouts: await cardioWorkouts,
    checkIns: await checkIns,
    selfChecks: await selfChecks,
    goals: await goals,
    now: now,
    observations: await observations,
  );
}

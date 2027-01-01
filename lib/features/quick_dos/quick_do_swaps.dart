import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/providers/health_log_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

const _log = ELogger('QuickDoSwaps');

/// Today's swap rounds. Asks the coach for a new one whenever what currently
/// hurts in the Health log differs from what the last round answered.
final quickDoSwapRoundsProvider = FutureProvider<List<QuickDoSwapRound>>((
  ref,
) async {
  final HealthLog healthLog = await ref.watch(healthLogProvider.future);
  final DateTime now = ref.watch(currentTimeProvider)();
  final List<QuickDoMark> marks = await ref.read(quickDoMarksProvider.future);
  const store = QuickDoSwapStore();
  final List<QuickDoSwapRound> rounds = await store.roundsOn(now);

  final today = TrainingHistory(sessions: const [], now: now);
  final SymptomLog current = healthLog.symptomsAsOf(now).currentOnly(today);
  final String symptomsNow = current.symptoms
      .map(
        (symptom) => '${symptom.name}:${symptom.latestSeverity}'.toLowerCase(),
      )
      .sorted()
      .join(', ');
  final QuickDoSwapRound? lastRound = rounds.lastOrNull;
  if (symptomsNow == (lastRound?.symptomsAnswered ?? '')) return rounds;

  final List<PlannedQuickDo> toCome = QuickDoDay(day: now, marks: marks)
      .quickDos
      .where((quickDo) => !quickDo.isDone && quickDo.at.isAfter(now))
      .toList();
  if (toCome.isEmpty) return rounds;
  try {
    final List<QuickDoSwap> swaps = symptomsNow.isEmpty
        ? const []
        : await ref
              .read(llmServiceProvider)
              .suggestQuickDoSwaps(
                symptomLines: current.coachLines(today),
                quickDosToCome: toCome,
              );
    // A newer read of the Health log has taken over.
    if (!ref.mounted) return rounds;
    final updated = [
      ...rounds,
      QuickDoSwapRound(
        decidedAt: ref.read(currentTimeProvider)(),
        symptomsAnswered: symptomsNow,
        swaps: swaps,
      ),
    ];
    await store.save(updated);
    return updated;
  } catch (error, stackTrace) {
    _log.warn('No quick-do swaps from the coach: $error');
    if (error is! LlmRequestException && error is! TimeoutException) {
      error.offerReport('Quick-do swaps', stackTrace);
    }
    return rounds;
  }
});

/// The day's swap rounds, kept on this device.
class const QuickDoSwapStore() {
  static const _prefsKey = 'quick_do_swap_rounds';

  /// Oldest first.
  Future<List<QuickDoSwapRound>> roundsOn(DateTime day) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_prefsKey);
    if (saved == null) return const [];
    return [
      for (final round in jsonDecode(saved) as List<dynamic>)
        QuickDoSwapRound.fromJson(round as Map<String, dynamic>),
    ].where((round) => round.decidedAt.startOfDay == day.startOfDay).toList();
  }

  /// Replaces what was saved, earlier days included.
  Future<void> save(List<QuickDoSwapRound> rounds) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _prefsKey,
      jsonEncode([for (final round in rounds) round.toJson()]),
    );
  }
}

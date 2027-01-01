import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/features/quick_dos/quick_do_swaps.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/providers/health_log_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

const _neckSwap = QuickDoSwap(
  slot: 1,
  move: QuickDo.neckSideStretch,
  reason: 'For your neck',
);

class _Coach() extends Fake implements LlmService {
  final List<List<String>> heard = [];

  @override
  Future<List<QuickDoSwap>> suggestQuickDoSwaps({
    required List<String> symptomLines,
    required List<PlannedQuickDo> quickDosToCome,
  }) async {
    heard.add(symptomLines);
    return const [_neckSwap];
  }
}

void main() {
  final DateTime eight = DateTime(2026, 3, 10, 8);
  late _Coach coach;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    coach = _Coach();
  });

  HealthLog hurting(List<String> parts) => HealthLog.fromRows(
    noteRows: [
      {
        'date_time': eight.toIso8601String(),
        'symptoms_list': jsonEncode([
          for (final part in parts)
            {'major_component': part, 'severity_level': 4},
        ]),
      },
    ],
    conditionRows: const [],
  );

  Future<List<QuickDoSwapRound>> roundsAt(DateTime now, HealthLog log) {
    final container = ProviderContainer(
      overrides: [
        healthLogProvider.overrideWith((ref) => Stream.value(log)),
        currentTimeProvider.overrideWithValue(() => now),
        quickDoMarksProvider.overrideWithValue(const AsyncData([])),
        llmServiceProvider.overrideWithValue(coach),
      ],
    );
    addTearDown(container.dispose);
    container.listen(quickDoSwapRoundsProvider, (_, _) {});
    return container.read(quickDoSwapRoundsProvider.future);
  }

  test('the coach is asked once for each change in what hurts', () async {
    final first = await roundsAt(eight, hurting(['neck']));
    expect(first.single.swaps.single.move, QuickDo.neckSideStretch);

    await roundsAt(eight, hurting(['neck']));
    expect(coach.heard, hasLength(1));

    final changed = await roundsAt(eight, hurting(['neck', 'back']));
    expect(coach.heard, hasLength(2));
    expect(changed, hasLength(2));
  });

  test('nothing hurting asks nothing, and undoes the swaps to come', () async {
    expect(await roundsAt(eight, hurting([])), isEmpty);

    await roundsAt(eight, hurting(['neck']));
    final after = await roundsAt(
      DateTime(2026, 3, 10, 11),
      const HealthLog.empty(),
    );

    expect(coach.heard, hasLength(1));
    expect(after.last.swaps, isEmpty);
  });
}

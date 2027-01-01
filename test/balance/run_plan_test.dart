import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/freedom_observation.dart';

import '../support/made_up_people.dart';

extension on TrainingHistory {
  RunPlan get planByFixedRules =>
      RunPlan.byFixedRules(this, const SymptomLog());
}

class const _Outing(
  final int ago,
  final int seconds, [
  final AnkleResponse? nextDay,
  final CardioType type = CardioType.outdoorRun,
]);

void main() {
  final now = MadeUpPerson.now;

  RunPlan planAfter(
    List<_Outing> outings, {
    List<BodyComplaint> complaints = const [],
  }) => TrainingHistory(
    sessions: const [],
    cardioWorkouts: [
      for (final (index, outing) in outings.indexed)
        CardioWorkout(
          id: '$index',
          externalWorkoutId: '$index',
          activityType: outing.type,
          startedAt: now.shiftedByDays(-outing.ago),
          endedAt: now
              .shiftedByDays(-outing.ago)
              .add(Duration(seconds: outing.seconds)),
          durationSeconds: outing.seconds,
          distanceMeters: 2000,
          routeAvailable: false,
          sourceName: 'Made up',
        ),
    ],
    observations: [
      for (final outing in outings)
        if (outing.nextDay case final nextDay?)
          FreedomObservation(
            day: now.shiftedByDays(-outing.ago).dayKey,
            measure: FreedomMeasure.ankles,
            phase: FreedomPhase.nextDay,
            reading: nextDay.label,
          ),
    ],
    checkIns: [
      if (complaints.isNotEmpty)
        MadeUpPerson.checkIn(daysAgo: 0, complaints: complaints),
    ],
    now: now,
  ).planByFixedRules;

  int stepAfter(List<_Outing> outings) =>
      WalkJog.steps.indexOf((planAfter(outings) as WalkJogToday).walkJog);

  const long = 40 * 60;
  const quiet = AnkleResponse.unnoticed;

  test('no step asks for much more than the one before', () {
    for (var step = 1; step < WalkJog.steps.length; step++) {
      final before = WalkJog.steps[step - 1];
      final after = WalkJog.steps[step];
      final added = after.totalJogSeconds - before.totalJogSeconds;
      expect(added, inInclusiveRange(60, 150), reason: after.label);
      expect(after.jogSeconds, greaterThanOrEqualTo(before.jogSeconds));
    }
  });

  test('it adds only after a run that reached the last jog and went '
      'unnoticed', () {
    expect(stepAfter([]), 0);
    expect(stepAfter([const _Outing(2, 21 * 60, quiet)]), 1);
    expect(stepAfter([const _Outing(2, 21 * 60 - 1, quiet)]), 0);
    expect(stepAfter([const _Outing(2, long)]), 0);
    expect(stepAfter([const _Outing(2, long, AnkleResponse.aware)]), 0);
    expect(
      stepAfter([
        const _Outing(8, long, quiet),
        const _Outing(5, long, quiet),
        const _Outing(3, long, AnkleResponse.sore),
      ]),
      1,
    );
  });

  test('the last step repeats and the first cannot go lower', () {
    expect(
      stepAfter([
        for (var run = 20; run > 0; run--) _Outing(run * 3, long, quiet),
      ]),
      WalkJog.steps.length - 1,
    );
    expect(stepAfter([const _Outing(3, long, AnkleResponse.changed)]), 0);
  });

  test('time off eases back at 14 days and starts again at 28', () {
    List<_Outing> threeRunsEnding(int ago) => [
      for (final earlier in [6, 3, 0]) _Outing(ago + earlier, long, quiet),
    ];
    expect(stepAfter(threeRunsEnding(13)), 3);
    expect(stepAfter(threeRunsEnding(14)), 2);
    expect(stepAfter(threeRunsEnding(27)), 2);
    expect(stepAfter(threeRunsEnding(28)), 0);
    expect(
      stepAfter([...threeRunsEnding(40), const _Outing(5, long, quiet)]),
      1,
    );
  });

  test('two runs in a day count once, and a stopped recording not at all', () {
    expect(
      stepAfter([
        const _Outing(4, long, quiet),
        const _Outing(4, long, quiet),
        const _Outing(1, 4 * 60),
      ]),
      1,
    );
  });

  test('days between runs, longer after a sore one', () {
    final today = planAfter([const _Outing(0, long)]) as RunAnotherDay;
    expect(today.title, 'Run done for today');
    expect(planAfter([const _Outing(1, long, quiet)]), isA<RunAnotherDay>());
    expect(planAfter([const _Outing(2, long, quiet)]), isA<WalkJogToday>());
    expect(
      planAfter([const _Outing(2, long, AnkleResponse.sore)]),
      isA<RunAnotherDay>(),
    );
    expect(
      planAfter([const _Outing(3, long, AnkleResponse.sore)]),
      isA<WalkJogToday>(),
    );
  });

  test('sore ankles today mean no run, whatever made them sore', () {
    expect(
      planAfter(
        [],
        complaints: const [
          BodyComplaint(
            majorComponent: 'Ankle',
            minorComponent: 'Right back',
            severityLevel: 3,
          ),
        ],
      ).reason,
      contains('right back ankle'),
    );
    const walkThen = _Outing.new;
    expect(
      planAfter([
        walkThen(1, long, AnkleResponse.sore, CardioType.outdoorWalk),
      ]),
      isA<RunAnotherDay>(),
    );
    expect(
      planAfter([
        walkThen(1, long, AnkleResponse.aware, CardioType.outdoorWalk),
      ]),
      isA<WalkJogToday>(),
    );
  });
}

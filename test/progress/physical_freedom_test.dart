import 'dart:async';

import 'package:ethan_ui/testing.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/app/workouts_home.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/cardio/recent_outings.dart';
import 'package:workouts/features/progress/mobility_check.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';

import '../program/program_test_app.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

class _Answers() extends Fake implements FreedomRepository {
  final saved = <String, FreedomObservation>{};
  final updates = StreamController<List<FreedomObservation>>.broadcast();
  @override
  Stream<List<FreedomObservation>> watchAll() async* {
    yield saved.values.toList();
    yield* updates.stream;
  }

  @override
  Future<void> save(FreedomObservation observation) async {
    saved[observation.id] = observation;
    updates.add(saved.values.toList());
  }
}

void main() {
  final now = MadeUpPerson.now;
  final yesterday = now.shiftedByDays(-1);
  CardioWorkout outing(
    String id,
    CardioType type,
    int minutes, {
    int ago = 1,
    double meters = 1700,
  }) {
    final start = now.shiftedByDays(-ago);
    return CardioWorkout(
      id: id,
      externalWorkoutId: id,
      activityType: type,
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      durationSeconds: minutes * 60,
      distanceMeters: meters,
      averageHeartRateBpm: 125,
      routeAvailable: false,
      sourceName: 'Made up',
    );
  }

  final walks = [
    outing('first', CardioType.indoorWalk, 25),
    outing('second', CardioType.outdoorWalk, 25),
  ];
  final run = outing('run', CardioType.indoorRun, 12);
  FreedomObservation answer(String value) => FreedomObservation(
    day: yesterday.dayKey,
    measure: FreedomMeasure.ankles,
    phase: FreedomPhase.nextDay,
    reading: value,
  );
  PhysicalFreedom report(
    List<CardioWorkout> workouts, [
    List<FreedomObservation> answers = const [],
  ]) => TrainingHistory(
    sessions: [],
    cardioWorkouts: workouts,
    observations: answers,
    now: now,
  ).freedom;
  test(
    'foreground additions accept only new walks and runs on these two days',
    () {
      final recent = RecentOutings(now, {'old'});
      bool accepts(
        DateTime start, {
        String id = 'new',
        String type = 'indoorWalk',
      }) => recent.includes({
        'externalWorkoutId': id,
        'startDate': start.toUtc().toIso8601String(),
        'activityType': type,
      });
      expect(accepts(yesterday.startOfDay), isTrue);
      expect(
        accepts(yesterday.startOfDay.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(accepts(now, id: 'OLD'), isFalse);
      expect(accepts(now, type: 'rowing'), isFalse);
      expect(accepts(now, type: 'outdoorRun'), isTrue);
      expect(accepts(now, type: 'unknown'), isFalse);
    },
  );
  test(
    'a day is counted once and mixed activity cannot earn the run milestone',
    () {
      final mixed = report([...walks, run, run], [answer('Didn’t notice')]);
      expect(mixed.days.single.seconds, 3720);
      expect(mixed.yesterday!.kind, Outing.mixed);
      expect(mixed.runs.longest(mixed.days, unnoticed: true), isNull);
      final alone = report([run], [answer('Didn’t notice')]);
      expect(alone.runs.longest(alone.days, unnoticed: true), run);
      expect(alone.ask, isFalse);
      expect(report([run]).ask, isTrue);
      expect(report([outing('brief', CardioType.outdoorWalk, 4)]).ask, isFalse);
      expect(report([outing('short', CardioType.outdoorRun, 5)]).ask, isTrue);
      expect(report([], [answer('Sore')]).coachNotes, isEmpty);
      expect(
        report([run], [answer('Sore')]).coachNotes.single,
        contains('Sore'),
      );
      expect(report([run], [answer('Skip')]).yesterday!.response, isNull);
      expect(report([run], [answer('Skip')]).ask, isFalse);
      expect(
        report([outing('two', CardioType.outdoorWalk, 20, ago: 2)]).ask,
        isFalse,
      );
    },
  );
  test('baseline and after results compare distinct dates at the four-week boundary', () {
    final freedom = report([], [
      for (final ago in [0, 27, 28, 55, 56])
        FreedomObservation(
          day: now.shiftedByDays(-ago).dayKey,
          measure: FreedomMeasure.overhead,
          phase: FreedomPhase.before,
          reading: ago < 28 ? 'Free' : 'Restricted',
        ),
      FreedomObservation(
        day: now.dayKey,
        measure: FreedomMeasure.overhead,
        phase: FreedomPhase.after,
        reading: 'Some tension',
      ),
    ]);
    expect(
      freedom.trend(FreedomMeasure.overhead, FreedomPhase.before),
      '4 weeks before 0/2 free → last 4 weeks 2/2 free',
    );
    expect(
      freedom.trend(FreedomMeasure.overhead, FreedomPhase.after),
      '0/1 free in the last 4 weeks',
    );
    expect(freedom.coachNotes.single, contains('Free'));
  });
  test('only a next-day baseline can show that freedom lasted', () {
    final freedom = report([], [
      for (final ago in [1, 3, 5])
        FreedomObservation(
          day: now.shiftedByDays(-ago).dayKey,
          measure: FreedomMeasure.opening,
          phase: FreedomPhase.after,
          reading: 'Free',
        ),
      for (final ago in [0, 2, 5])
        FreedomObservation(
          day: now.shiftedByDays(-ago).dayKey,
          measure: FreedomMeasure.opening,
          phase: FreedomPhase.before,
          reading: ago == 0 ? 'Free' : 'Restricted',
        ),
    ]);
    expect(
      freedom.overnight(FreedomMeasure.opening),
      'Still free next day · 1 of 2 paired checks',
    );
    expect(freedom.overnight(FreedomMeasure.overhead), isNull);
  });
  test('every posture and mobility measure has one guide, and it explains '
      'exactly the answers offered', () {
    final guided = [
      for (final check in MobilityCheck.values) ...check.measures,
    ];
    expect(
      guided,
      unorderedEquals(
        [...FreedomMeasure.values]..remove(FreedomMeasure.ankles),
      ),
    );
    for (final check in MobilityCheck.values) {
      for (final measure in check.measures.where((each) => !each.distance)) {
        expect(check.answers.map((answer) => answer.answer), measure.options);
      }
    }
  });
  for (final window in {
    'phone': EScreenFixture.ethansIphone,
    'mac': EScreenFixture.macWindow(width: 1100, height: 800),
  }.entries) {
    testWidgets(
      'one tap follows two walks, with independent mobility on ${window.key}',
      (tester) async {
        final store = _Answers();
        addTearDown(store.updates.close);
        final person = MadeUpPerson(
          cardioWorkouts: [
            ...walks,
            outing('recent', CardioType.outdoorRun, 12, ago: 5),
            outing('earlier', CardioType.indoorRun, 10, ago: 35, meters: 1300),
            outing(
              'earlier_walk',
              CardioType.indoorWalk,
              30,
              ago: 30,
              meters: 1900,
            ),
          ],
        );
        await RenderedScreen.show(
          tester,
          screen: window.value,
          home: const WorkoutsHome(),
          overrides: appRecordsOf(person, freedom: store),
          body: (rendered) async {
            Future<void> select(String label) async {
              final target = find.text(label).first;
              await tester.ensureVisible(target);
              await rendered.settle();
              await tester.tap(target);
              await rendered.settle();
            }

            expect(find.text('How do your ankles feel today?'), findsOneWidget);
            await rendered.capture('${window.key}_follow_up');
            await select('Aware');
            expect(store.saved.values.single.day, yesterday.dayKey);
            expect(find.text('How do your ankles feel today?'), findsNothing);
            await select('Progress');
            await select('Physical freedom');
            expect(find.text('Walking · over 45 min'), findsOneWidget);
            expect(find.textContaining('1 aware'), findsOneWidget);
            await rendered.capture('${window.key}_freedom');
            // Never answered, so the first check opens its own instructions.
            expect(find.text(MobilityCheck.posture.setUp), findsOneWidget);
            expect(find.text(MobilityCheck.turn.setUp), findsNothing);
            for (final check in MobilityCheck.values) {
              if (check != MobilityCheck.posture) await select(check.label);
              expect(find.text(check.setUp), findsOneWidget);
              expect(find.text(check.shouldFeel), findsOneWidget);
              await tester.ensureVisible(find.text(check.label));
              await rendered.settle();
              await rendered.capture('${window.key}_guide_${check.name}');
            }
            await select('Natural');
            await select('After stretching');
            await select('Some effort');
            expect(store.saved.length, 3);
            await select('Before stretching');
            expect(find.textContaining('1/1 natural'), findsOneWidget);
            await select('Manage');
            await select('Hide');
            await select('Done');
            expect(find.text('How do your ankles feel today?'), findsNothing);
            await rendered.capture('${window.key}_mobility');
          },
        );
      },
    );
  }
}

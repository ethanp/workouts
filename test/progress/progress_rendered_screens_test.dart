import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/progress/answer_card.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';
import 'progress_test_app.dart';

/// Lays out every Progress screen on the phone and a Mac window, and writes
/// PNGs of them when a RENDER_DIR is given.
void main() {
  final screens = {
    'phone': EScreenFixture.ethansIphone,
    'mac': EScreenFixture.macWindow(width: 1100, height: 800),
  };
  final people = {
    'a': MadeUpPerson.a(),
    'b': MadeUpPerson.b(),
    'c': MadeUpPerson.c(),
    'none': MadeUpPerson(),
    'runs_and_gaps': _runnerWithGaps(),
  };

  for (final MapEntry(key: window, value: screen) in screens.entries) {
    testWidgets('history charts up to today on the $window', (tester) async {
      await RenderedScreen.show(
        tester,
        screen: screen,
        home: progressInTabs(),
        overrides: recordsOf(_runnerUpToNow()),
        body: (rendered) async {
          await openProgressTab(rendered, tester);
          for (final chart in ['Cardio', 'Run Distance', 'Run Trends']) {
            final chip = find.text(chart);
            await tester.scrollUntilVisible(
              chip,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.ensureVisible(chip);
            await rendered.settle();
            await tester.tap(chip);
            await rendered.settle();
            await rendered.capture(
              '${window}_history_${chart.toLowerCase().replaceAll(' ', '_')}',
            );
          }
        },
      );
    });

    for (final MapEntry(key: name, value: person) in people.entries) {
      testWidgets('Progress of $name on the $window', (tester) async {
        await RenderedScreen.show(
          tester,
          screen: screen,
          home: progressInTabs(),
          overrides: recordsOf(person),
          body: (rendered) async {
            await openProgressTab(rendered, tester);
            await rendered.captureScrolled('${window}_$name');
          },
        );
      });
    }

    for (final (name, person, answer) in [
      ('a', people['a']!, 'Comfort'),
      ('a', people['a']!, 'Strength'),
      ('a', people['a']!, 'Stamina'),
      ('a', people['a']!, 'Movement'),
      ('runs_and_gaps', people['runs_and_gaps']!, 'Stamina'),
      ('none', people['none']!, 'Movement'),
    ]) {
      testWidgets('$answer evidence of $name on the $window', (tester) async {
        await RenderedScreen.show(
          tester,
          screen: screen,
          home: progressInTabs(),
          overrides: recordsOf(person),
          body: (rendered) async {
            await openProgressTab(rendered, tester);
            final card = find.ancestor(
              of: find.text(answer),
              matching: find.byType(AnswerCard),
            );
            await tester.scrollUntilVisible(
              card,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.ensureVisible(card);
            await rendered.settle();
            await tester.tap(card);
            await rendered.settle();
            await rendered.captureScrolled(
              '${window}_${name}_${answer.toLowerCase()}',
            );
            if (answer != 'Movement' || name != 'a') return;
            await tester.tap(find.text('Do the movement check'));
            await rendered.settle();
            await rendered.captureScrolled('${window}_self_check');
          },
        );
      });
    }
  }
}

/// Forty outdoor runs, so the running charts have something to show.
MadeUpPerson _runnerUpToNow() {
  final today = DateUtils.dateOnly(MadeUpPerson.now);
  return MadeUpPerson(
    cardioWorkouts: [
      for (var runsBack = 40; runsBack >= 0; runsBack--)
        _madeUpRun(today.subtract(Duration(days: 4 * runsBack)), runsBack),
    ],
  );
}

CardioWorkout _madeUpRun(DateTime day, int runsBack) => CardioWorkout(
  id: 'made-up-run-$runsBack',
  externalWorkoutId: 'made-up-run-$runsBack',
  activityType: CardioType.outdoorRun,
  startedAt: day.add(const Duration(hours: 7)),
  endedAt: day.add(const Duration(hours: 7, minutes: 30)),
  durationSeconds: 30 * 60,
  distanceMeters: 4000 + 40.0 * (40 - runsBack) + 600 * (runsBack % 3),
  averageHeartRateBpm: 140,
  zoneTime: const HrZoneTime(zone2: 24 * 60),
  hasHrSamples: true,
  routeAvailable: false,
  sourceName: 'Made up',
);

MadeUpPerson _runnerWithGaps() => MadeUpPerson(
  sessions: MadeUpPerson.d().sessions,
  cardioWorkouts: [
    for (var weeksBack = 0; weeksBack <= 8; weeksBack++)
      MadeUpPerson.cardio(
        daysAgo: 7 * weeksBack + 1,
        zoneTwoMinutes: weeksBack == 2 || weeksBack == 5
            ? null
            : 180 - 12 * weeksBack,
        type: CardioType.outdoorRun,
        metersPerHeartbeat: 1.3 - 0.02 * weeksBack,
      ),
  ],
);

import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/features/cardio/cardio_detail_screen.dart';
import 'package:workouts/features/cardio/stamina_by_workout_chart.dart';
import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/apple_health_unreadable.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

import '../progress/progress_test_app.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

/// Null zones mean no heart rate was recorded.
CardioWorkout _cardioWorkout({
  CardioType type = CardioType.elliptical,
  required int daysAgo,
  DateTime? startingAt,
  int minutes = 10,
  HrZoneTime? zones,
  double? averageBpm,
}) {
  final startedAt = startingAt ?? MadeUpPerson.daysBeforeNow(daysAgo, hour: 8);
  return CardioWorkout(
    id: '${type.name}-$daysAgo',
    externalWorkoutId: 'health-${type.name}-$daysAgo',
    activityType: type,
    startedAt: startedAt,
    endedAt: startedAt.add(Duration(minutes: minutes)),
    durationSeconds: minutes * 60,
    distanceMeters: 0,
    averageHeartRateBpm: averageBpm,
    averageMets: 5.8,
    zoneTime: zones ?? HrZoneTime.zero,
    hasHrSamples: zones != null,
    routeAvailable: false,
    sourceName: 'Made-up Watch',
  );
}

/// The week of now began 2 days ago.
final _today = _cardioWorkout(
  daysAgo: 0,
  zones: const HrZoneTime(zone1: 430, zone2: 146),
  averageBpm: 111,
);

final _earlier = [
  _cardioWorkout(
    daysAgo: 1,
    zones: const HrZoneTime(zone1: 60, zone2: 540),
    averageBpm: 124,
  ),
  _cardioWorkout(daysAgo: 4),
  _cardioWorkout(
    daysAgo: 7,
    minutes: 24,
    zones: const HrZoneTime(zone1: 120, zone2: 600, zone3: 600, zone4: 100),
    averageBpm: 149,
  ),
  _cardioWorkout(daysAgo: 9, minutes: 1, zones: const HrZoneTime(zone1: 40)),
  for (final daysAgo in [12, 14, 17, 20, 22, 25, 28])
    _cardioWorkout(
      daysAgo: daysAgo,
      zones: const HrZoneTime(zone1: 90, zone2: 480),
      averageBpm: 121,
    ),
];

List<CardioHeartRateSample> _heartRateOf(CardioWorkout workout) => [
  for (var second = 0; second < workout.durationSeconds; second += 5)
    CardioHeartRateSample.fromHealthKit(
      workoutId: workout.id,
      sampleIndex: second ~/ 5,
      timestamp: workout.startedAt.add(Duration(seconds: second)),
      bpm: 95 + (second / 24).round() + (second % 40) ~/ 10,
    ),
];

Future<void> _show(
  WidgetTester tester, {
  required CardioWorkout workout,
  List<CardioWorkout> others = const [],
  required Future<List<CardioHeartRateSample>> Function() heartRate,
  EScreenFixture screen = EScreenFixture.ethansIphone,
  required Future<void> Function(ERenderedScreen rendered) body,
}) => showWorkoutsScreen(
  tester,
  screen: screen,
  home: EMainTabScreen(
    tabs: [
      EMainTab(
        icon: Icons.insights,
        label: 'Progress',
        screen: CardioDetailScreen(workout: workout),
      ),
      const EMainTab(
        icon: Icons.map_outlined,
        label: 'Program',
        screen: SizedBox(),
      ),
    ],
  ),
  overrides: <Override>[
    ...recordsOf(MadeUpPerson(cardioWorkouts: [workout, ...others])),
    cardioHeartRateSamplesProvider(workout.id)
        .overrideWith((ref) => heartRate()),
    cardioRoutePointsProvider(workout.id).overrideWith((ref) async => const []),
    cardioWorkoutEventsProvider(workout.id)
        .overrideWith((ref) => Stream.value(const [])),
  ],
  body: body,
);

void main() {
  for (final (window, screen) in [
    ('phone', EScreenFixture.ethansIphone),
    ('mac', EScreenFixture.macWindow(width: 1100, height: 800)),
  ]) {
    testWidgets('says what the workout did for stamina on the $window', (
      tester,
    ) async {
      await _show(
        tester,
        workout: _today,
        others: _earlier,
        screen: screen,
        heartRate: () async => _heartRateOf(_today),
        body: (rendered) async {
          await rendered.captureScrolled('${window}_elliptical');
          expect(find.text('Easy cardio'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byType(StaminaByWorkoutChart),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await rendered.settle();
          expect(find.text('Compare recent'), findsOneWidget);
          expect(
            find.text(
              'Past 7 days: 16 of 150p, 6p from this workout, '
              '1 without heart rate',
            ),
            findsOneWidget,
          );
          for (final (daysAgo, sessionMinutes, cardioPoints) in [
            (0, '10m', '6p'),
            (4, '10m', '–'),
            (7, '24m', '26p'),
          ]) {
            final numbersAndDate = tester
                .widgetList<Text>(
                  find.descendant(
                    of: find.byKey(ValueKey('elliptical-$daysAgo')),
                    matching: find.byType(Text),
                  ),
                )
                .map((text) => text.data);
            expect(numbersAndDate.take(2), [sessionMinutes, cardioPoints]);
          }

          await tester.tap(find.byKey(const ValueKey('elliptical-7')));
          await rendered.settle();
          expect(
            find.textContaining(': 24 min, 26 cardio points · 149 bpm'),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const ValueKey('elliptical-4')));
          await rendered.settle();
          expect(
            find.textContaining(': 10 min · no heart rate'),
            findsOneWidget,
          );
          await rendered.capture('${window}_elliptical_other_tapped');
        },
      );
    });
  }

  for (final type in CardioType.values) {
    testWidgets('${type.displayName} bars stand as tall as the cardio points '
        'of each color', (tester) async {
      const zones = HrZoneTime(zone1: 240, zone2: 600, zone3: 240, zone4: 200);
      await _show(
        tester,
        workout: _cardioWorkout(type: type, daysAgo: 0, zones: zones),
        others: [
          _cardioWorkout(
            type: type,
            daysAgo: 3,
            minutes: 60,
            zones: const HrZoneTime(zone2: 660),
          ),
        ],
        heartRate: () async => const [],
        body: (rendered) async {
          await tester.scrollUntilVisible(
            find.byType(StaminaByWorkoutChart),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await rendered.settle();
          Map<Color, double> sectionHeights(int daysAgo) => {
            for (final section
                in find
                    .descendant(
                      of: find.byKey(ValueKey('${type.name}-$daysAgo')),
                      matching: find.byType(ColoredBox),
                    )
                    .evaluate())
              (section.widget as ColoredBox).color: section.size!.height,
          };
          // 1320 cardio seconds, the most of the two, fill the 100 pixels.
          final Map<Color, double> mixed = sectionHeights(0);
          expect(mixed[HrZonePalette.zone1], closeTo(100 * 120 / 1320, 0.01));
          expect(mixed[HrZonePalette.zone2], closeTo(100 * 600 / 1320, 0.01));
          expect(mixed[HrZonePalette.zone3], closeTo(100 * 300 / 1320, 0.01));
          expect(mixed[HrZonePalette.zone4], closeTo(100 * 300 / 1320, 0.01));
          for (final name in ['Zone 1', 'Zone 2', 'Zone 3', 'Zone 4']) {
            expect(find.text(name), findsOneWidget);
          }
          expect(find.text('Zone 5'), findsNothing);
          expect(
            sectionHeights(3)[HrZonePalette.zone2],
            closeTo(50, 0.01),
            reason: 'a longer session with fewer cardio points is shorter',
          );
        },
      );
    });
  }

  for (final (daysAgo, words) in [(0, 'Today'), (1, 'Yesterday')]) {
    testWidgets('the summary dates a workout $words', (tester) async {
      await _show(
        tester,
        workout: _cardioWorkout(
          daysAgo: 0,
          startingAt: clock.now().shiftedByDays(-daysAgo),
        ),
        heartRate: () async => const [],
        body: (rendered) async =>
            expect(find.textContaining('$words '), findsOneWidget),
      );
    });
  }

  testWidgets('the longest summary fits on one line of the phone', (
    tester,
  ) async {
    final lateYesterday = clock
        .now()
        .shiftedByDays(-1)
        .startOfDay
        .add(const Duration(hours: 22, minutes: 58));
    await _show(
      tester,
      workout: _cardioWorkout(
        daysAgo: 1,
        startingAt: lateYesterday,
        minutes: 118,
        zones: const HrZoneTime(zone3: 118 * 60),
      ),
      heartRate: () async => const [],
      body: (rendered) async {
        await rendered.capture('phone_longest_summary');
        expect(find.text('Steady cardio'), findsOneWidget);
        expect(find.text('Yesterday 10:58 PM'), findsOneWidget);
        expect(find.text('118m · 148p'), findsOneWidget);
      },
    );
  });

  testWidgets('a workout without heart rate reads as unknown, not zero', (
    tester,
  ) async {
    await _show(
      tester,
      workout: _cardioWorkout(daysAgo: 0),
      heartRate: () async => const [],
      body: (rendered) async {
        expect(find.text('10m'), findsOneWidget);
        expect(find.text('Compare recent'), findsNothing);
        expect(find.textContaining('Past 7 days'), findsNothing);
        expect(
          find.text('No heart rate was recorded for this workout.'),
          findsOneWidget,
        );
        await rendered.capture('phone_no_heart_rate');
      },
    );
  });

  for (final (name, answer, words, button) in [
    (
      'access_not_asked',
      () async => throw AppleHealthUnreadable.accessNotAsked,
      'has not been given access yet',
      'Allow Apple Health',
    ),
    (
      'on_the_mac',
      () async => throw AppleHealthUnreadable.notOnThisDevice,
      'Open this workout on your iPhone',
      null,
    ),
    (
      'access_turned_off',
      () async => <CardioHeartRateSample>[],
      'To turn on access, open the Health app',
      null,
    ),
    (
      'read_failed',
      () async => throw PlatformException(code: 'fetch_zones_hr_failed'),
      'Apple Health could not be read',
      'Try again',
    ),
  ]) {
    testWidgets('heart rate line when $name', (tester) async {
      await _show(
        tester,
        workout: _today,
        others: _earlier,
        heartRate: answer,
        body: (rendered) async {
          await tester.scrollUntilVisible(
            find.textContaining(words),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await rendered.settle();
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(
            find.byType(FilledButton),
            button == null ? findsNothing : findsOneWidget,
          );
          if (button != null) expect(find.text(button), findsOneWidget);
          await rendered.capture('phone_$name');
        },
      );
    });
  }
}

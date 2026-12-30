import 'dart:math' as math;

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/heart_rate_summary.dart';
import 'package:workouts/widgets/cardio_metrics_card.dart';
import 'package:workouts/widgets/heart_rate_average_and_peak_marks.dart';

import '../support/rendered_screen.dart';

final _startedAt = DateTime(2026, 6, 17, 8);

List<HeartRateSample> _samplesOf(List<int> bpms) => [
  for (final (index, bpm) in bpms.indexed)
    HeartRateSample(
      id: 'sample-$index',
      sessionId: 'workout',
      timestamp: _startedAt.add(Duration(seconds: index * 5)),
      bpm: bpm,
      source: 'made up',
    ),
];

/// Wanders like a real workout: slow drift, small jitter, a few intervals.
List<int> _wanderingBpms(int seed, {int count = 360}) {
  final random = math.Random(seed);
  var bpm = 90.0;
  return List.generate(count, (index) {
    final target = 125 + 25 * math.sin(index / (20 + seed * 7));
    bpm += (target - bpm) * 0.05 + random.nextDouble() * 4 - 2;
    return bpm.round();
  });
}

final _walkedRoute = [
  for (var index = 0; index < 180; index++)
    CardioRoutePoint(
      id: 'point-$index',
      workoutId: 'workout',
      pointIndex: index,
      latitude: 40 + index * 0.00013 + 0.0002 * math.sin(index / 9),
      longitude: -75,
      recordedAt: _startedAt.add(Duration(seconds: index * 10)),
    ),
];

void main() {
  test('the average is the stored one when the workout has it', () {
    final samples = _samplesOf([100, 120, 140, 140]);
    expect(HeartRateSummary(samples).averageBpm, 125);
    expect(
      HeartRateSummary(samples, recordedAverageBpm: 118.6).averageBpm,
      119,
    );
    expect(HeartRateSummary(samples).peak, samples[2]);
  });

  const plotArea = Rect.fromLTRB(38, 20, 330, 128);
  for (final (name, bpms) in [
    ('a steady climb', List.generate(120, (index) => 95 + index ~/ 4)),
    ('a steady fall', List.generate(120, (index) => 150 - index ~/ 4)),
    ('a flat line', List.filled(120, 110)),
    ('two samples', [100, 130]),
    ('a spike at the start', [160, ...List.filled(100, 100)]),
    for (var seed = 0; seed < 20; seed++)
      ('wandering $seed', _wanderingBpms(seed)),
  ]) {
    test('labels stay readable for $name', () {
      final low = (bpms.min / 10).floor() * 10;
      final high = math.max(low + 10, (bpms.max / 10).ceil() * 10);
      double yOf(num bpm) =>
          plotArea.bottom - (bpm - low) / (high - low) * plotArea.height;
      final line = [
        for (final (index, bpm) in bpms.indexed)
          Offset(
            plotArea.left + plotArea.width * index / (bpms.length - 1),
            yOf(bpm),
          ),
      ];
      final summary = HeartRateSummary(_samplesOf(bpms));
      final marks = HeartRateAverageAndPeakMarks(
        plotArea: plotArea,
        heartRateLine: line,
        peak: line[bpms.indexOf(bpms.max)],
        peakBpm: summary.peak.bpm,
        averageY: yOf(summary.averageBpm),
        averageBpm: summary.averageBpm,
        color: EColors.danger,
      );

      expect(marks.averageLabel.overlaps(marks.peakLabel), isFalse);
      for (final label in [marks.averageLabel, marks.peakLabel]) {
        expect(label.top, greaterThanOrEqualTo(0));
        expect(label.bottom, lessThanOrEqualTo(plotArea.bottom));
        expect(label.left, greaterThanOrEqualTo(plotArea.left));
        expect(label.right, lessThanOrEqualTo(plotArea.right));
      }
      expect(line.where(marks.peakLabel.contains), isEmpty);
    });
  }

  for (final (window, screen) in [
    ('phone', EScreenFixture.ethansIphone),
    ('mac', EScreenFixture.macWindow(width: 1100, height: 800)),
  ]) {
    testWidgets('the card names what it charts on the $window', (tester) async {
      final wandering = _samplesOf(_wanderingBpms(2));
      await RenderedScreen.show(
        tester,
        screen: screen,
        home: ColoredBox(
          color: EColors.background,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(ELayout.spaceLg),
              child: Column(
                children: [
                  CardioMetricsCard(samples: wandering),
                  ELayout.vSpace.md,
                  CardioMetricsCard(
                    samples: wandering,
                    routePoints: _walkedRoute,
                  ),
                ],
              ),
            ),
          ),
        ),
        body: (rendered) async {
          await rendered.capture('${window}_heart_rate_cards');
          expect(find.text('Heart rate'), findsOneWidget);
          expect(find.text('Heart rate and speed'), findsOneWidget);
        },
      );
    });
  }
}

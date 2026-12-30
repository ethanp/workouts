import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/history/charts/outdoor_run_trends.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/widgets/metric_trend.dart';

import '../support/made_up_people.dart';

void main() {
  test('running ease comes only from outdoor runs with heart rate', () {
    final List<MetricTrend> trends = const OutdoorRunTrends().build(
      workouts: [
        MadeUpPerson.cardio(
          daysAgo: 1,
          zoneTwoMinutes: 30,
          type: CardioType.outdoorRun,
          metersPerHeartbeat: 1.3,
        ),
        MadeUpPerson.cardio(
          daysAgo: 5,
          zoneTwoMinutes: null,
          type: CardioType.outdoorRun,
        ),
        MadeUpPerson.cardio(
          daysAgo: 8,
          zoneTwoMinutes: 30,
          type: CardioType.indoorCycle,
          metersPerHeartbeat: 2,
        ),
        MadeUpPerson.cardio(
          daysAgo: 9,
          zoneTwoMinutes: 30,
          type: CardioType.outdoorRun,
          metersPerHeartbeat: 1.1,
        ),
      ],
      bestEfforts: const [],
    );

    final ease = trends.singleWhere((trend) => trend.label == 'Running ease');
    expect(ease.points.map((point) => point.value), [1.1, 1.3]);
    expect(ease.lowerIsBetter, isFalse);
    expect(ease.formatValue(1.3), '1.30 m/beat');
  });
}

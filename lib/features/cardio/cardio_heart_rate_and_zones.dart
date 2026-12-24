import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cardio_detail_card.dart';
import 'heart_rate_not_shown_card.dart';
import 'workout_polarization_card.dart';

import 'package:workouts/models/cardio_heart_rate_sample.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/widgets/cardio_metrics_card.dart';

class const CardioHeartRateAndZones({
  required final CardioWorkout workout,
  required final AsyncValue<List<CardioHeartRateSample>> heartRateSamplesAsync,
  required final List<CardioRoutePoint> routePoints,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return heartRateSamplesAsync.when(
      data: (cardioHeartRateSamples) {
        if (cardioHeartRateSamples.isEmpty) {
          return _belowTheCardAbove(HeartRateNotShownCard(workout: workout));
        }
        return Column(
          children: [
            ELayout.vSpace.md,
            CardioMetricsCard(
              samples: cardioHeartRateSamples.mapL(
                (sample) => HeartRateSample(
                  id: sample.id,
                  sessionId: sample.workoutId,
                  timestamp: sample.timestamp,
                  bpm: sample.bpm,
                  source: 'cardio_import',
                ),
              ),
              routePoints: routePoints,
              recordedAverageBpm: workout.averageHeartRateBpm,
            ),
            ELayout.vSpace.md,
            WorkoutPolarizationCard(samples: cardioHeartRateSamples),
          ],
        );
      },
      loading: () => _belowTheCardAbove(_readingAppleHealth()),
      error: (error, _) => _belowTheCardAbove(
        HeartRateNotShownCard(workout: workout, error: error),
      ),
    );
  }

  Widget _belowTheCardAbove(Widget card) => Padding(
    padding: const EdgeInsets.only(top: ELayout.spaceMd),
    child: card,
  );

  Widget _readingAppleHealth() => CardioDetailCard(
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        ELayout.hSpace.sm,
        Text('Reading heart rate from Apple Health', style: EText.caption),
      ],
    ),
  );
}

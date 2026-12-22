import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/lift_suggestion.dart';
import 'package:workouts/balance/strength_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/location_equipment.dart';
import 'package:workouts/models/training_location.dart';

extension NextTime on StrengthMove {
  /// "Next time: try 100 lb", stepping kettlebells and clubs through the
  /// weights at any of [locations]. Null where there is no weight to suggest.
  String? nextTimeLabel(
    TrainingHistory history,
    List<TrainingLocation> locations,
  ) {
    final suggestion = history.liftSuggestion(
      exercise,
      availableWeights: [
        for (final place in locations) ...place.weightsFor(exercise),
      ],
    );
    final suggested = suggestion?.suggestedWeight?.spacedLabel(unit);
    if (suggested == null) return null;
    return switch (suggestion!.change) {
      LiftChange.heavier => 'Next time: try $suggested',
      LiftChange.same => 'Next time: stay at $suggested',
      LiftChange.lighter => 'Next time: start back at $suggested',
      LiftChange.noWeight => null,
    };
  }
}

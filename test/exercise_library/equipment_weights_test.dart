import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

const _metricStack = WorkoutExercise(
  id: 'cable',
  name: 'Made-up Cable Pull',
  modality: ExerciseModality.reps,
  prescription: '',
  equipmentWeights: EquipmentWeights(
    step: WeightStep(5, WeightUnit.kilograms),
    shownIn: WeightUnit.pounds,
  ),
);

void main() {
  List<String> pressed(
    Weight Function(Weight from) next,
    Weight from,
    int times,
  ) {
    final shown = <String>[];
    for (var press = 0; press < times; press++) {
      from = next(from);
      shown.add(from.inputValue(WeightUnit.pounds));
    }
    return shown;
  }

  test('a metric stack read in pounds goes up and down the same weights', () {
    final step = _metricStack.weightStep;
    const none = Weight.kilograms(0);
    expect(pressed(step.above, none, 5), ['11', '22', '33', '44', '55']);
    expect(pressed(step.below, const Weight.kilograms(20), 5), [
      '33', '22', '11', '0', '0', //
    ]);
  });

  test('a weight logged earlier as rounded pounds is on its step', () {
    final step = _metricStack.weightStep;
    for (final (pounds, above, below) in [(44.0, 25, 15), (33.0, 20, 10)]) {
      final logged = Weight.pounds(pounds);
      expect(step.above(logged).kilograms, above);
      expect(step.below(logged).kilograms, below);
    }
  });

  test('a weight between steps goes to the nearest one each way', () {
    const step = WeightStep(5, WeightUnit.pounds);
    expect(step.above(Weight.pounds(52.5)).inputPounds(), '55');
    expect(step.below(Weight.pounds(52.5)).inputPounds(), '50');
    expect(step.above(Weight.pounds(50)).inputPounds(), '55');
    expect(step.atOrBelow(Weight.pounds(52.5)).inputPounds(), '50');
    expect(step.atOrBelow(Weight.pounds(2)).inputPounds(), '5');
  });

  test('every shown weight types back to itself', () {
    var weight = const Weight.kilograms(0);
    for (var plate = 1; plate <= 20; plate++) {
      weight = _metricStack.weightStep.above(weight);
      expect(
        _metricStack
            .weightFromInput(weight.inputValue(_metricStack.weightUnit))!
            .kilograms,
        plate * 5,
      );
    }
    expect(_metricStack.weightFromInput('60')!.pounds, closeTo(60, 0.001));
    expect(_metricStack.weightFromInput(''), isNull);
  });

  test('stored forms read back the same', () {
    for (final step in const [
      WeightStep(2.5, WeightUnit.kilograms),
      WeightStep(10, WeightUnit.pounds),
    ]) {
      expect(WeightStep.parse(step.label), step);
    }
    for (final text in [null, '', '5', '0 lb', '5 stone', '1.2.3 kg']) {
      expect(WeightStep.parse(text), isNull);
    }
    expect(
      WorkoutExercise.fromJson(_metricStack.toJson()).equipmentWeights,
      _metricStack.equipmentWeights,
    );
    final olderJson = _metricStack.toJson()..remove('equipmentWeights');
    expect(
      WorkoutExercise.fromJson(olderJson).equipmentWeights,
      const EquipmentWeights(),
    );
  });
}

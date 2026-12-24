import 'dart:math' as math;

import 'package:json_annotation/json_annotation.dart';
import 'package:workouts/models/weight.dart';

/// How far apart the weights are on a piece of equipment, such as 5 kg on a
/// cable stack. The weights themselves are its multiples: 5, 10, 15 kg.
class const WeightStep(final double amount, final WeightUnit unit) {
  /// Reads "5 kg" or "2.5 lb", the form [label] writes. Null for anything
  /// else, or an amount that is not above zero.
  static WeightStep? parse(String? text) {
    final RegExpMatch? match = _written.firstMatch(text?.trim() ?? '');
    if (match == null) return null;
    final double amount = double.parse(match[1]!);
    final WeightUnit unit = WeightUnit.values.firstWhere(
      (unit) => unit.label == match[2],
    );
    return amount <= 0 ? null : WeightStep(amount, unit);
  }

  static final _written = RegExp(r'^(\d+(?:\.\d+)?) ?(kg|lb)$');

  String get label =>
      '${amount == amount.roundToDouble() ? amount.round() : amount} '
      '${unit.label}';

  /// The next weight on the equipment that is heavier than [from].
  Weight above(Weight from) =>
      _multiple(((from.kilograms + _closeEnough) / _kilograms).floor() + 1);

  /// The next lighter one, down to no weight.
  Weight below(Weight from) => _multiple(
    math.max(0, ((from.kilograms - _closeEnough) / _kilograms).ceil() - 1),
  );

  Weight nearest(Weight weight) =>
      _multiple((weight.kilograms / _kilograms).round());

  /// The heaviest at or below [weight], but never less than one step.
  Weight atOrBelow(Weight weight) => _multiple(
    math.max(1, ((weight.kilograms + _closeEnough) / _kilograms).floor()),
  );

  double get _kilograms => _multiple(1).kilograms;

  /// A 20 kg stack logged as "44 lb" is stored as 19.96 kg. Half a pound of
  /// slack keeps that on its step, so the next one up is 25 kg and not 20.
  double get _closeEnough => math.min(0.5 / poundsPerKilogram, _kilograms / 4);

  Weight _multiple(int count) => unit == WeightUnit.pounds
      ? Weight.pounds(amount * count)
      : Weight.kilograms(amount * count);

  @override
  bool operator ==(Object other) =>
      other is WeightStep && other.amount == amount && other.unit == unit;

  @override
  int get hashCode => Object.hash(amount, unit);
}

/// What someone said about the weights on an exercise's equipment. Null means
/// they have not said, and the exercise goes by its kind of equipment.
class const EquipmentWeights({
  final WeightStep? step,
  final WeightUnit? shownIn,
}) {
  /// From the text columns `weight_step` ("5 kg") and `weight_unit` ("lb").
  factory stored({String? step, String? unit}) => EquipmentWeights(
    step: WeightStep.parse(step),
    shownIn: WeightUnit.values
        .where((weightUnit) => weightUnit.label == unit)
        .firstOrNull,
  );

  @override
  bool operator ==(Object other) =>
      other is EquipmentWeights &&
      other.step == step &&
      other.shownIn == shownIn;

  @override
  int get hashCode => Object.hash(step, shownIn);
}

class const EquipmentWeightsConverter()
    extends JsonConverter<EquipmentWeights, Map<String, dynamic>> {
  @override
  EquipmentWeights fromJson(Map<String, dynamic> json) =>
      EquipmentWeights.stored(
        step: json['step'] as String?,
        unit: json['unit'] as String?,
      );

  @override
  Map<String, dynamic> toJson(EquipmentWeights object) => {
    'step': ?object.step?.label,
    'unit': ?object.shownIn?.label,
  };
}

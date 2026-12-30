import 'package:json_annotation/json_annotation.dart';

const poundsPerKilogram = 2.2046226218;

enum WeightUnit({required final String label}) {
  pounds(label: 'lb'),
  kilograms(label: 'kg'),
}

class const Weight.kilograms(final double kilograms) {
  factory pounds(double pounds) {
    return Weight.kilograms(pounds / poundsPerKilogram);
  }

  double get pounds => kilograms * poundsPerKilogram;

  static Weight? fromInput(String input, WeightUnit unit) {
    final displayWeight = double.tryParse(input.trim());
    if (displayWeight == null) return null;
    if (unit == WeightUnit.kilograms) return Weight.kilograms(displayWeight);
    return Weight.pounds(displayWeight);
  }

  String format(WeightUnit unit) {
    if (unit == WeightUnit.kilograms) return formatKilograms();
    return formatPounds();
  }

  String inputValue(WeightUnit unit) {
    if (unit == WeightUnit.kilograms) return inputKilograms();
    return inputPounds();
  }

  String spacedLabel(WeightUnit unit) => '${inputValue(unit)} ${unit.label}';

  String formatPounds() => '${inputPounds()}lb';

  String formatKilograms() => '${_formatNumber(kilograms)}kg';

  /// A weight made in kilograms reads as whole pounds: the 35 kg plate of a
  /// metric stack is `77`, where `77.2` would claim a precision nobody uses.
  String inputPounds() =>
      _isRoundInKilograms ? '${pounds.round()}' : _formatNumber(pounds);

  bool get _isRoundInKilograms {
    final double halfKilograms = kilograms * 2;
    return (halfKilograms - halfKilograms.roundToDouble()).abs() < 1e-6;
  }

  String inputKilograms() => _formatNumber(kilograms);

  /// One decimal at most, dropped when it rounds to zero: a pound value that
  /// drifted through kilogram storage (114.99) reads `115`, not `115.0`.
  static String _formatNumber(double weight) {
    final String oneDecimal = weight.toStringAsFixed(1);
    if (!oneDecimal.endsWith('.0')) return oneDecimal;
    return oneDecimal.substring(0, oneDecimal.length - 2);
  }

  @override
  bool operator ==(Object other) {
    return other is Weight && other.kilograms == kilograms;
  }

  @override
  int get hashCode => kilograms.hashCode;

  @override
  String toString() => 'Weight(${formatKilograms()})';
}

extension LoadedWeight on Weight? {
  /// This weight when it loads an exercise; null when there is none. A stored
  /// zero is none too.
  Weight? get load {
    final Weight? weight = this;
    if (weight == null || weight.kilograms <= 0) return null;
    return weight;
  }
}

class const NullableWeightKilogramsConverter()
    extends JsonConverter<Weight?, num?> {
  @override
  Weight? fromJson(num? json) =>
      json == null ? null : Weight.kilograms(json.toDouble());

  @override
  num? toJson(Weight? object) => object?.kilograms;
}

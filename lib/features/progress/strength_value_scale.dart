import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';

/// A scale around [values] rather than from zero, so a gain is visible. It
/// spans at least a fifth of the largest value, so that day-to-day noise and a
/// flat run of sets still look flat.
EChartValueScale scaleShowingStrengthChange(List<double> values) {
  final highest = values.max;
  final lowest = values.min;
  final widest = math.max(highest - lowest, highest / 5);
  final span = widest > 0 ? widest : 1.0;
  final middle = (highest + lowest) / 2;
  final step = (span / 3).niceNumber(round: true);
  final bottom = ((middle - span / 2) / step).floor() * step;
  final stepCount = ((middle + span / 2 - bottom) / step).ceil();
  final top = bottom + stepCount * step;
  return EChartValueScale.fixed(
    min: bottom,
    max: top,
    ticks: [for (var tick = 0; tick <= stepCount; tick++) bottom + tick * step],
  );
}

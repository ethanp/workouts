import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/heart_rate_sample.dart';

/// The average and maximum that a heart rate chart and the text around it
/// both show, so they cannot disagree. [_samples] must not be empty.
class HeartRateSummary(
  final List<HeartRateSample> _samples, {

  /// The average already stored for the workout, which other cards show. Wins
  /// over the mean of the samples, since the samples may be unevenly spaced.
  final num? _recordedAverageBpm,
}) {
  late final int averageBpm =
      (_recordedAverageBpm ??
              _samples.map((sample) => sample.bpm).sum / _samples.length)
          .round();

  /// The earliest sample at the maximum.
  late final HeartRateSample peak = _samples.reduce(
    (highest, sample) => sample.bpm > highest.bpm ? sample : highest,
  );

  int get latestBpm => _samples.last.bpm;
}

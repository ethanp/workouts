/// A single plotted day: the trailing 7-day total ([rollingValue]) and its
/// double-smoothed counterpart ([smoothedValue]).
class const RollingDailyPoint({
  required final DateTime date,
  required final double rollingValue,
  required final double smoothedValue,

  /// Something in the 7 days went unmeasured, so [rollingValue] is a floor.
  final bool totalIsIncomplete = false,

  /// Enough is likely missing around this day that [smoothedValue] misleads.
  final bool trendReadsTooLow = false,
});

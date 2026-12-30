/// Wall time inside a session that its clock leaves out: a finished pause, or
/// time cut from the session afterwards.
class const UncountedStretch({
  required final DateTime from,
  required final DateTime to,

  /// True for cut time, whose heart rate is not part of the session either.
  required final bool removesHeartRate,
}) {
  factory UncountedStretch.fromJson(Map<String, dynamic> json) =>
      UncountedStretch(
        from: DateTime.parse(json['from'] as String).toLocal(),
        to: DateTime.parse(json['to'] as String).toLocal(),
        removesHeartRate: json['removesHeartRate'] as bool,
      );

  Map<String, Object?> toJson() => {
    'from': from.toUtc().toIso8601String(),
    'to': to.toUtc().toIso8601String(),
    'removesHeartRate': removesHeartRate,
  };

  /// How much of this stretch lies after [instant].
  Duration after(DateTime instant) {
    final Duration overlap = to.difference(
      from.isAfter(instant) ? from : instant,
    );
    return overlap.isNegative ? Duration.zero : overlap;
  }
}

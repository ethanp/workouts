enum FreedomMeasure({
  required final String label,
  final bool distance = false,
}) {
  ankles(label: 'Ankles'),
  posture(label: 'Resting posture'),
  overhead(label: 'Overhead reach'),
  opening(label: 'Wide-arm opening'),
  turnLeft(label: 'Upper-back turn · left'),
  turnRight(label: 'Upper-back turn · right'),
  kneeLeft(label: 'Knee to wall · left', distance: true),
  kneeRight(label: 'Knee to wall · right', distance: true);

  List<String> get options => switch (this) {
    ankles => AnkleResponse.values.map((response) => response.label).toList(),
    posture => const ['Effortful', 'Some effort', 'Natural'],
    kneeLeft || kneeRight => const [],
    _ => const ['Restricted', 'Some tension', 'Free'],
  };
}

enum AnkleResponse({
  required final String label,

  /// Running waits until this has passed.
  final bool asksForRest = false,
}) {
  unnoticed(label: 'Didn’t notice'),
  aware(label: 'Aware'),
  sore(label: 'Sore', asksForRest: true),
  changed(label: 'Changed my movement', asksForRest: true),
}

enum FreedomPhase { nextDay, before, after, visibility }

/// The date of the activity for next-day responses, otherwise the check date.
/// A correction from another device targets the same day and phase.
class const FreedomObservation({
  required final String day,
  required final FreedomMeasure measure,
  required final FreedomPhase phase,
  required final String reading,
}) {
  factory fromRow(Map<String, Object?> row) => FreedomObservation(
    day: row['day']! as String,
    measure: FreedomMeasure.values.byName(row['measure']! as String),
    phase: FreedomPhase.values.byName(row['phase']! as String),
    reading: row['reading']! as String,
  );

  String get id => key(measure, phase, day);
  static String key(FreedomMeasure measure, FreedomPhase phase, String day) =>
      '${phase.name}-${measure.name}-$day';

  /// Null when skipped, and for measures other than the ankles.
  AnkleResponse? get ankleResponse => measure != FreedomMeasure.ankles
      ? null
      : AnkleResponse.values
            .where((response) => response.label == reading)
            .firstOrNull;

  String get display => measure.distance ? '$reading in' : reading;
  DateTime get date => DateTime.parse(day);
}

import 'package:collection/collection.dart';

/// The person's steps toward an effortless deep squat, easiest first. Stored by
/// name, so renaming a constant needs a migration.
enum DeepSquatStep {
  holdPost(
    title: 'Hold on to a post, 30 s',
    hint: 'Sit back against your grip',
  ),
  heelsRaised(
    title: 'Heels on a plate, 30 s',
    hint: 'Knees forward, chest tall',
  ),
  flatFeet(title: 'Flat feet, 30 s', hint: 'Whole foot down, nothing held'),
  flatFeetLong(title: 'Flat feet, 2 min', hint: 'Chest up, breathing freely'),
  cold(title: 'Drop in cold', hint: 'No warm-up, no thought');

  const DeepSquatStep({required this.title, required this.hint});

  final String title;
  final String hint;
}

class const DeepSquatHold({
  required final String id,
  required final DeepSquatStep step,
  required final DateTime heldAt,
  required final Duration duration,
});

class const DeepSquatPath({
  /// The steps the person marked as easy, each with when.
  required final Map<DeepSquatStep, DateTime> easySince,
  required final List<DeepSquatHold> holds,
}) {
  /// The easiest step not yet marked; the last one once all are.
  DeepSquatStep get currentStep =>
      DeepSquatStep.values.firstWhereOrNull(
        (step) => !easySince.containsKey(step),
      ) ??
      DeepSquatStep.values.last;

  Duration? longestHoldAt(DeepSquatStep step) => maxBy(
    holds.where((hold) => hold.step == step),
    (hold) => hold.duration,
  )?.duration;
}

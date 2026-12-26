import 'package:workouts/models/freedom_observation.dart';

/// What one answer looks like from the outside, so that the same movement gets
/// the same answer on another day.
class const AnswerMeaning(final String answer, final String meaning);

/// A posture or mobility check as it is performed. Sides share one setup, so a
/// two-sided check holds a [FreedomMeasure] for each.
enum MobilityCheck({
  required final String label,
  required final List<FreedomMeasure> measures,
  required final String setUp,
  required final String movement,
  required final String lookFor,
  required final String shouldFeel,
  required final List<AnswerMeaning> answers,
}) {
  posture(
    label: 'Resting posture',
    measures: [FreedomMeasure.posture],
    setUp: 'Stand side-on to a mirror, barefoot, feet hip-width apart, arms hanging.',
    movement:
        'Shake out your arms, take two slow breaths and stop trying to stand '
        'well. Then look.',
    lookFor:
        'Ear, shoulder and hip roughly in one line. Shoulders not rolled '
        'forward or pulled back.',
    shouldFeel:
        'Weight even through both feet, easy breathing, nothing gripping in '
        'your neck or lower back.',
    answers: [
      AnswerMeaning('Effortful', 'I slump as soon as I stop holding it'),
      AnswerMeaning('Some effort', 'Close, but I keep making corrections'),
      AnswerMeaning('Natural', 'Lined up without thinking about it'),
    ],
  ),
  overhead(
    label: 'Overhead reach',
    measures: [FreedomMeasure.overhead],
    setUp:
        'Stand with your hips, upper back and head against a wall, heels a few '
        'inches out. Ease your lower back toward it.',
    movement:
        'Elbows straight, thumbs pointing back, raise both arms slowly until '
        'your thumbs touch the wall. Stop if your back arches or elbows bend.',
    lookFor:
        'Thumbs on the wall while your lower back and ribs stay where they '
        'started.',
    shouldFeel:
        'A long stretch under the arms and down your sides. Not a pinch on '
        'top of the shoulder.',
    answers: [
      AnswerMeaning('Restricted', 'My back arches or elbows bend first'),
      AnswerMeaning('Some tension', 'Thumbs touch, but I have to push'),
      AnswerMeaning('Free', 'Thumbs touch and I could stay there'),
    ],
  ),
  opening(
    label: 'Wide-arm opening',
    measures: [FreedomMeasure.opening],
    setUp:
        'Lie on your back on the floor, knees bent, feet flat. Arms straight '
        'out to the sides, palms up.',
    movement:
        'Slide both arms along the floor into a wide V, about halfway to '
        'overhead. Stop where a hand or elbow lifts.',
    lookFor:
        'Hands and elbows stay on the floor. Lower back does not arch and '
        'shoulders do not creep up to your ears.',
    shouldFeel:
        'A broad stretch across the chest. Not a pinch at the front of the '
        'shoulder or tingling in the hands.',
    answers: [
      AnswerMeaning('Restricted', 'Something lifts before the V'),
      AnswerMeaning('Some tension', 'I reach the V with a strong stretch'),
      AnswerMeaning('Free', 'Arms rest in the V, heavy and relaxed'),
    ],
  ),
  turn(
    label: 'Upper-back turn',
    measures: [FreedomMeasure.turnLeft, FreedomMeasure.turnRight],
    setUp:
        'Sit tall on a firm chair, feet flat, a pillow held between your '
        'knees. Cross your arms over your chest.',
    movement:
        'Turn your chest slowly to one side as far as it goes without '
        'forcing. Come back, then do the other side.',
    lookFor:
        'Hips and knees keep facing forward, and you turn without leaning. '
        'Halfway to the side, 45°, is the landmark.',
    shouldFeel:
        'The turn happens between your shoulder blades, with a mild stretch '
        'around the ribs. Not a twist in the lower back.',
    answers: [
      AnswerMeaning('Restricted', 'I stop before halfway, or have to lean'),
      AnswerMeaning('Some tension', 'I reach halfway, but it feels tight'),
      AnswerMeaning('Free', 'Halfway or further, and easy'),
    ],
  ),
  kneeToWall(
    label: 'Knee to wall',
    measures: [FreedomMeasure.kneeLeft, FreedomMeasure.kneeRight],
    setUp:
        'Barefoot, face a wall with a tape measure on the floor. Point one '
        'foot straight at the wall, the other behind you.',
    movement:
        'Bend the front knee to touch the wall with the heel down. Move the '
        'foot back a little at a time until the knee only just touches.',
    lookFor:
        'Heel flat the whole time, knee in line with your second toe, arch '
        'not collapsing inward.',
    shouldFeel:
        'A stretch low in the calf, near the Achilles. If the front of the '
        'ankle pinches, stop there and measure that.',
    answers: [
      AnswerMeaning('Inches', 'From the tip of your big toe to the wall'),
    ],
  ),
}

extension MeasuredSide on FreedomMeasure {
  /// Null when the check has no sides.
  String? get side => switch (this) {
    FreedomMeasure.turnLeft || FreedomMeasure.kneeLeft => 'Left',
    FreedomMeasure.turnRight || FreedomMeasure.kneeRight => 'Right',
    _ => null,
  };
}

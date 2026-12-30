import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/exercise_cue.dart';

void main() {
  test('a cue that says how many or how long states a count', () {
    const counted = [
      'On each foot, make five slow circles clockwise and five counterclockwise.',
      'Glide your chin straight back. Hold each repetition for 3 seconds.',
      'Exhale for 6–8 seconds as your front ribs settle.',
      'Breathe in for five, out for five',
      'Pause for one breath at the top',
      'Do it twice',
      'Take 10 slow steps',
    ];
    expect(counted.where((cue) => !ExerciseCue.statesCount(cue)), isEmpty);
  });

  test('angles, loads, body parts and single things are not counts', () {
    const uncounted = [
      'Set the bench to about 30 degrees.',
      'Hips and knees bent roughly 90 degrees.',
      'Elbows 30 to 45 degrees from the body',
      'Lie in the 90/90 position',
      'Try the 15 lb club once every rep is smooth',
      'Two hands, soft knees',
      'Focus foot pressure between 2nd-3rd toes',
      'Count one cycle as one rep.',
      'Lift one foot without leaning',
      'Often done well. Keep the weight even.',
    ];
    expect(uncounted.where(ExerciseCue.statesCount), isEmpty);
  });
}

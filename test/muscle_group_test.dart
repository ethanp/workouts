import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/muscle_group.dart';

void main() {
  const Map<MuscleGroup, List<String>> exerciseNamesByGroup = {
    MuscleGroup.chest: [
      'Chest Press Machine',
      'Barbell Bench Press',
      'Incline Dumbbell Press',
      'Dumbbell Chest Fly',
      'Push-ups',
      'Doorway pec stretch at shoulder height',
    ],
    MuscleGroup.back: [
      'Chest-supported Row Machine',
      'Lat Pulldown',
      'Pull-up Bar Hang',
      'Kneeling bench lat stretch',
      'Cat-Camel',
    ],
    MuscleGroup.shoulders: [
      'Cable Lateral Raise',
      'Dumbbell Shoulder Press',
      'Reverse Fly',
      'Upright Row',
      'Forearm wall slides',
    ],
    MuscleGroup.arms: [
      'Dumbbell Bicep Curl',
      'Triceps Pushdown',
      'Close-Grip Bench Press',
      'Elbow Flexion/Extension',
    ],
    MuscleGroup.core: [
      'Dead Bug',
      'Bird Dog',
      'Forearm Plank',
      'Hanging Leg Raise',
      'Supine pelvic tilts',
    ],
    MuscleGroup.legs: [
      'Barbell Back Squat',
      'Barbell Romanian Deadlift',
      'Leg Curl Machine',
      'Leg Press',
      'Half-kneeling hip flexor stretch',
      'Quadruped rock-backs',
    ],
    MuscleGroup.calvesAndFeet: [
      'Seated calf raises',
      'Bent Leg Horizontal Calf Raise',
      'Seated ankle pumps',
      'Short Foot Drill',
      'Supported knee-to-wall rocks',
    ],
    MuscleGroup.neck: ['Chin Nods', 'Upper trapezius stretch'],
    MuscleGroup.other: ['Easy Walk', 'Sauna', '90/90 breathing'],
  };

  for (final MapEntry(key: muscleGroup, value: exerciseNames)
      in exerciseNamesByGroup.entries) {
    for (final exerciseName in exerciseNames) {
      test('$exerciseName trains ${muscleGroup.label}', () {
        expect(MuscleGroup.ofExerciseNamed(exerciseName), muscleGroup);
      });
    }
  }
}

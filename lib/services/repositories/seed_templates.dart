import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/weight.dart';

/// What a brand new library starts with.
///
/// An older build still on a device erases all workout data when it syncs a
/// `seed-template-` id other than this one, or a seed block exercise whose
/// stored planned sets lack a `weightKg` key. So keep this the only id, and
/// give every exercise here planned sets.
List<WorkoutTemplate> buildSeedTemplates() {
  return [_fullGymSession()];
}

WorkoutTemplate _fullGymSession() {
  return WorkoutTemplate(
    id: 'seed-template-full-gym-session-0001',
    name: 'At-home Warmup + Gym Strength',
    goal: 'Activation and gym strength',
    notes: 'Full session: 8-10 min at-home activation, then gym strength.',
    blocks: [_warmupActivationBlock(), _gymStrengthBlock()],
  );
}

WorkoutBlock _warmupActivationBlock() {
  return WorkoutBlock(
    id: 'seed-full-block-warmup-activation-0001',
    title: 'At-home Warmup / Activation',
    type: WorkoutBlockType.warmup,
    targetDuration: const Duration(minutes: 10),
    description:
        'Wake up feet, ankles, glutes, core, and split-stance control.',
    exercises: [
      _durationExercise(
        id: 'seed-full-ex-short-foot-drill-0001',
        name: 'Short Foot Drill',
        prescription: '2 x 20s per side',
        setCount: 2,
        duration: const Duration(seconds: 20),
        modality: ExerciseModality.hold,
        sidedness: Sidedness.oneSideAtATime,
        cues: ['Work one side at a time', 'Keep toes relaxed'],
      ),
      _durationExercise(
        id: 'seed-full-ex-ankle-circles-0001',
        name: 'Ankle Circles',
        prescription: '1 min each',
        setCount: 1,
        duration: const Duration(minutes: 1),
        modality: ExerciseModality.mobility,
        sidedness: Sidedness.oneSideAtATime,
        cues: ['Smooth circles', 'Move through full comfortable range'],
      ),
      _durationExercise(
        id: 'seed-full-ex-calf-rocks-0001',
        name: 'Calf Rocks',
        prescription: '1 min each',
        setCount: 1,
        duration: const Duration(minutes: 1),
        modality: ExerciseModality.mobility,
        cues: ['Rock slowly', 'Keep pressure through tripod foot'],
      ),
      _repsExercise(
        id: 'seed-full-ex-glute-bridge-0001',
        name: 'Glute Bridge',
        prescription: '2 x 10 slow reps',
        setCount: 2,
        reps: 10,
        cues: ['Slow reps', 'Reach knees forward as hips extend'],
      ),
      _repsExercise(
        id: 'seed-full-ex-bird-dog-0001',
        name: 'Bird Dog',
        prescription: '2 x 6 per side',
        setCount: 2,
        reps: 6,
        sidedness: Sidedness.alternating,
        cues: ['Keep pelvis level', 'Reach long instead of high'],
      ),
      _repsExercise(
        id: 'seed-full-ex-dead-bug-0001',
        name: 'Dead Bug',
        prescription: '2 x 6 per side',
        setCount: 2,
        reps: 6,
        sidedness: Sidedness.alternating,
        cues: ['Full exhale', 'Keep low back quiet'],
      ),
      _durationExercise(
        id: 'seed-full-ex-bodyweight-split-squat-hold-0001',
        name: 'Bodyweight Split Squat Hold',
        prescription: '20s per side',
        setCount: 1,
        duration: const Duration(seconds: 20),
        modality: ExerciseModality.hold,
        sidedness: Sidedness.oneSideAtATime,
        cues: ['Stay tall', 'Keep front foot grounded'],
      ),
    ],
  );
}

WorkoutBlock _gymStrengthBlock() {
  return WorkoutBlock(
    id: 'seed-full-block-gym-strength-0001',
    title: 'Gym Strength Block',
    type: WorkoutBlockType.strength,
    targetDuration: const Duration(minutes: 45),
    description: 'Barbell, machine and cable strength with controlled tempo and setup buffer.',
    exercises: [
      _repsExercise(
        id: 'seed-full-ex-chest-supported-row-machine-0001',
        name: 'Chest-supported Row Machine',
        prescription: '3 x 8-10',
        setCount: 3,
        reps: 8,
        weight: Weight.pounds(50),
        restDuration: const Duration(seconds: 90),
        cues: [
          'Keep chest glued to pad',
          'Shoulders down and back',
          'Slight pause at torso',
        ],
      ),
      _repsExercise(
        id: 'seed-full-ex-chest-press-machine-0001',
        name: 'Chest Press Machine',
        prescription: '3 x 8-10',
        setCount: 3,
        reps: 8,
        weight: Weight.pounds(50),
        restDuration: const Duration(seconds: 90),
        cues: ['Ribcage down', 'Smooth control', "Don't shrug"],
      ),
      _repsExercise(
        id: 'seed-full-ex-seated-cable-row-neutral-0001',
        name: 'Seated Cable Row (Neutral Grip)',
        prescription: '2 x 10',
        setCount: 2,
        reps: 10,
        weight: Weight.pounds(45),
        restDuration: const Duration(seconds: 75),
        cues: [
          'Let shoulder blades protract slightly forward',
          'Drive elbows back',
        ],
      ),
      _repsExercise(
        id: 'seed-full-ex-barbell-back-squat-0001',
        name: 'Barbell Back Squat',
        prescription: '2 x 8 light',
        setCount: 2,
        reps: 8,
        weight: Weight.pounds(45),
        restDuration: const Duration(seconds: 90),
        cues: ['Brace before you descend', 'Knees track over toes'],
      ),
      _repsExercise(
        id: 'seed-full-ex-barbell-romanian-deadlift-0001',
        name: 'Barbell Romanian Deadlift',
        prescription: '2 x 8 light',
        setCount: 2,
        reps: 8,
        weight: Weight.pounds(45),
        restDuration: const Duration(seconds: 90),
        cues: ['Push hips back', 'Keep the bar close to your legs'],
      ),
      _repsExercise(
        id: 'seed-full-ex-bent-leg-horizontal-calf-raise-0001',
        name: 'Bent Leg Horizontal Calf Raise',
        prescription: '2 x 12',
        setCount: 2,
        reps: 12,
        weight: Weight.pounds(70),
        restDuration: const Duration(seconds: 60),
        cues: ['Slow stretch at bottom', 'Slight pause at top'],
      ),
    ],
  );
}

WorkoutExercise _repsExercise({
  required String id,
  required String name,
  required String prescription,
  required int setCount,
  required int reps,
  Weight? weight,
  Duration? restDuration,
  Sidedness sidedness = Sidedness.together,
  required List<String> cues,
}) {
  return WorkoutExercise(
    id: id,
    name: name,
    modality: ExerciseModality.reps,
    prescription: prescription,
    targetSets: setCount,
    restDuration: restDuration,
    sidedness: sidedness,
    cues: cues,
    plannedSets: [
      for (var setIndex = 0; setIndex < setCount; setIndex++)
        PlannedSet(reps: reps, weight: weight),
    ],
  );
}

WorkoutExercise _durationExercise({
  required String id,
  required String name,
  required String prescription,
  required int setCount,
  required Duration duration,
  required ExerciseModality modality,
  required List<String> cues,
  Duration? restDuration,
  Sidedness sidedness = Sidedness.together,
}) {
  return WorkoutExercise(
    id: id,
    name: name,
    modality: modality,
    prescription: prescription,
    targetSets: setCount,
    restDuration: restDuration,
    sidedness: sidedness,
    cues: cues,
    workDuration: duration,
    plannedSets: [
      for (var setIndex = 0; setIndex < setCount; setIndex++)
        PlannedSet(duration: duration),
    ],
  );
}

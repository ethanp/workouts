import 'package:clock/clock.dart';
import 'package:workouts/services/repositories/freedom_repository.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/cardio/cardio_metrics_backfill.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/library/today_workout_provider.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_template.dart';

import '../progress/progress_test_app.dart';
import '../support/made_up_people.dart';

/// One exercise the app can explain, and one nobody has classified.
final explainedExercise = MadeUpPerson.backSquat(pounds: 135).copyWith(
  looksAfter: const [CareArea.legStrength, CareArea.core, CareArea.hips],
);

final unexplainedExercise = MadeUpPerson.weightedExercise(
  name: 'Mystery Carry',
  weight: Weight.pounds(0),
);

final madeUpTemplate = WorkoutTemplate(
  id: 'made-up-template',
  name: 'Full gym session',
  goal: 'Squat, press and pull',
  blocks: [
    WorkoutBlock(
      id: 'made-up-block',
      type: WorkoutBlockType.strength,
      title: 'Main lift',
      targetDuration: const Duration(minutes: 30),
      exercises: [explainedExercise, unexplainedExercise],
    ),
  ],
);

/// A session built for [madeUpRequest], waiting on Today.
final builtTemplate = WorkoutTemplate(
  id: 'made-up-built',
  name: 'Squats and core',
  goal: 'Strength',
  request: madeUpRequest,
  blocks: [
    WorkoutBlock(
      id: 'built-main',
      type: WorkoutBlockType.strength,
      title: 'Main lift',
      targetDuration: const Duration(minutes: 25),
      exercises: [explainedExercise],
    ),
    WorkoutBlock(
      id: 'built-core',
      type: WorkoutBlockType.core,
      title: 'Core circuit',
      rounds: 3,
      targetDuration: const Duration(minutes: 10),
      exercises: [
        MadeUpPerson.weightedExercise(
          name: 'Kettlebell Suitcase Carry',
          equipment: 'Kettlebell',
          kind: TrainingKind.kettlebellFunctional,
          weight: Weight.kilograms(16),
        ),
        MadeUpPerson.weightedExercise(
          name: 'Pilates Forearm Plank',
          kind: TrainingKind.pilatesBall,
          weight: Weight.pounds(0),
        ),
      ],
    ),
  ],
);

const madeUpRequest = 'something short at the gym';

class _NoActiveSession() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => null;
}

/// Every stream the three destinations read, fed from [person] and the made-up
/// library above. [ready] puts [builtTemplate] on Today.
List<Override> appRecordsOf(
  MadeUpPerson person, {
  bool ready = false,
  FreedomRepository? freedom,
}) => [
  ...recordsOf(
    person,
    freedom: freedom,
    locations: const [
      TrainingLocation(
        id: 'made-up-home',
        name: 'Home',
        equipment: 'Kettlebells 12, 16, 24 kg, clubs, mat',
      ),
      TrainingLocation(
        id: 'made-up-gym',
        name: 'Gym',
        equipment: 'Barbell, rack, cables',
      ),
    ],
  ),
  isOfflineProvider.overrideWithValue(false),
  cardioMetricsBackfillProvider.overrideWith((ref) async {}),
  activeSessionProvider.overrideWith(_NoActiveSession.new),
  todayWorkoutReferenceProvider.overrideWith(
    (ref) => Stream.value(
      ready
          ? TodayWorkoutReference(
              dayKey: clock.now().dayKey,
              templateId: builtTemplate.id,
              request: madeUpRequest,
              reason:
                  'You asked for something short at the gym, and your legs '
                  'are due some heavier work.',
            )
          : null,
    ),
  ),
  workoutTemplatesProvider.overrideWith(
    (ref) => Stream.value([madeUpTemplate, builtTemplate]),
  ),
  allExercisesProvider.overrideWith(
    (ref) async => [explainedExercise, unexplainedExercise],
  ),
  goalsStreamProvider.overrideWith((ref) => Stream.value(person.goals)),
  backgroundNotesStreamProvider.overrideWith(
    (ref) => Stream.value([
      BackgroundNote(
        id: 'made-up-note',
        content: 'Prefers mornings. Has a rack and kettlebells nearby.',
        category: NoteCategory.preference,
        createdAt: MadeUpPerson.now,
        updatedAt: MadeUpPerson.now,
      ),
    ]),
  ),
  influencesProvider.overrideWith(
    (ref) => Stream.value([
      const TrainingInfluence(
        id: 'made-up-influence',
        name: 'A made-up coach',
        description: 'Strength that carries into old age.',
        principles: ['Lift twice a week'],
        isActive: true,
      ),
    ]),
  ),
];

import 'package:collection/collection.dart';
import 'package:workouts/models/training_kind.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The two ways of loading whose starting weight is held down.
enum LoadedImplement() {
  kettlebellOrClub,
  barbell;

  static final _fixed = RegExp(r'kettlebell|\bkbs?\b|club|\bmaces?\b');
  static final _barbellNamed = RegExp(r'barbell|trap bar|hex bar');
  static final _usuallyOnABar = RegExp(
    r'back squat|front squat|deadlift|bench press|overhead press',
  );
  static final _otherLoading = RegExp(r'dumbbell|cable|machine|band');

  /// Null for anything else. The training kind decides when neither the name
  /// nor the equipment says.
  static LoadedImplement? of(
    String exerciseName, {
    String? equipment,
    TrainingKind? kind,
  }) {
    final gear = '$exerciseName ${equipment ?? ''}'.toLowerCase();
    if (_fixed.hasMatch(gear)) return kettlebellOrClub;
    if (_barbellNamed.hasMatch(gear)) return barbell;
    if (_otherLoading.hasMatch(gear)) return null;
    return switch (kind) {
      TrainingKind.kettlebellFunctional ||
      TrainingKind.heavyClub => kettlebellOrClub,
      TrainingKind.gymStrength when _usuallyOnABar.hasMatch(gear) => barbell,
      _ => null,
    };
  }
}

/// What the free-text equipment of saved places says can be done there.
extension LocationEquipment on TrainingLocation {
  static final _gymGear = RegExp(r'barbell|dumbbell|rack|machine|cable|plates');
  static final _kettlebell = RegExp(r'kettlebell|\bkbs?\b');
  static final _club = RegExp(r'club|\bmaces?\b');

  /// A comma before a word starts the next item; one between numbers does not.
  static final _itemBreak = RegExp(r'[;\n]|,(?=\s*[a-z])|\.(?=\s)');
  static final _weightList = RegExp(
    r'((?:\d+(?:\.\d+)?\s*(?:,|/|&|and)?\s*)+)(kg|kgs|lbs?|pounds?)\b',
  );

  static final _commercialGym = RegExp(r'\bgym\b|barbell');

  /// What "the gym" in a request means. Dumbbells at home do not make one.
  bool get isGym => _commercialGym.hasMatch('$name $equipment'.toLowerCase());

  /// A place with no equipment written down rules nothing out.
  bool allows(TrainingKind kind) {
    final gear = equipment.toLowerCase();
    if (gear.trim().isEmpty) return true;
    return switch (kind) {
      TrainingKind.gymStrength => _gymGear.hasMatch(gear),
      TrainingKind.kettlebellFunctional => _kettlebell.hasMatch(gear),
      TrainingKind.heavyClub => _club.hasMatch(gear),
      TrainingKind.pilatesBall || TrainingKind.chiGongMobility => true,
    };
  }

  /// The kettlebells or clubs listed here that [exercise] is done with; empty
  /// for any other exercise.
  List<Weight> weightsFor(WorkoutExercise exercise) =>
      weightsForGear('${exercise.name} ${exercise.equipment ?? ''}');

  /// Like [weightsFor], from any text naming the implement.
  List<Weight> weightsForGear(String description) {
    final gear = description.toLowerCase();
    final implement = [
      _kettlebell,
      _club,
    ].firstWhereOrNull((pattern) => pattern.hasMatch(gear));
    if (implement == null) return const [];
    return [
      for (final item in equipment.toLowerCase().split(_itemBreak))
        if (implement.hasMatch(item))
          for (final list in _weightList.allMatches(item))
            for (final number in RegExp(
              r'\d+(\.\d+)?',
            ).allMatches(list.group(1)!))
              list.group(2)!.startsWith('k')
                  ? Weight.kilograms(double.parse(number.group(0)!))
                  : Weight.pounds(double.parse(number.group(0)!)),
    ];
  }
}

import 'package:ethan_utils/ethan_utils.dart';

/// The part of the body an exercise mainly trains. Stored by name in
/// `exercises.muscle_group`, so renaming a constant needs a migration.
enum MuscleGroup() {
  arms,
  back,
  calvesAndFeet,
  chest,
  core,
  legs,
  neck,
  shoulders,

  /// Trains no particular muscle group: cardio, breathing, sauna. An exercise
  /// nobody has classified yet has a null group instead.
  other;

  String get label =>
      this == calvesAndFeet ? 'Calves & feet' : nameAsCapitalizedWords;

  /// Null when [name] is missing or from a newer build.
  static MuscleGroup? fromName(String? name) => values.asNameMap()[name];
}

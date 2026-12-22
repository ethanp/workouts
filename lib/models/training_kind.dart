import 'package:ethan_utils/ethan_utils.dart';

/// The kinds of training the balanced plan draws from. Cardio is absent on
/// purpose: it is a Watch workout, never part of a session.
enum TrainingKind({
  final String? _label,

  /// Reads after "is due", as in "Rotation and shoulders are due".
  required final String looksAfterLabel,
}) {
  gymStrength(looksAfterLabel: 'leg, push and pull strength'),
  kettlebellFunctional(
    label: 'Kettlebell and functional',
    looksAfterLabel: 'core, balance and everyday strength',
  ),
  heavyClub(looksAfterLabel: 'rotation and shoulders'),
  pilatesBall(
    label: 'Pilates and balance ball',
    looksAfterLabel: 'core control and spine support',
  ),
  chiGongMobility(
    label: 'Chi gong and mobility',
    looksAfterLabel: 'posture, balance and calm',
  );

  String get label => _label ?? nameAsCapitalizedWords;

  static TrainingKind? fromName(String? name) =>
      values.where((kind) => kind.name == name).firstOrNull;
}

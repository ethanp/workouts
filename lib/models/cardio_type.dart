import 'package:ethan_utils/ethan_utils.dart';

enum CardioType({
  required this.primaryWork,
  required this.hasDistance,
  required this.hasRoute,
  this.vehicleSpeedMetersPerSecond,
}) {
  outdoorRun(
    primaryWork: CardioPrimaryWork.distanceAndPace,
    hasDistance: true,
    hasRoute: true,
    vehicleSpeedMetersPerSecond: 6.71,
  ),
  indoorRun(
    primaryWork: CardioPrimaryWork.distanceAndPace,
    hasDistance: true,
    hasRoute: false,
  ),
  outdoorWalk(
    primaryWork: CardioPrimaryWork.distanceAndPace,
    hasDistance: true,
    hasRoute: true,
    vehicleSpeedMetersPerSecond: 3.13,
  ),
  indoorWalk(
    primaryWork: CardioPrimaryWork.distanceAndPace,
    hasDistance: true,
    hasRoute: false,
  ),
  indoorCycle(
    primaryWork: CardioPrimaryWork.machineDistanceAndMets,
    hasDistance: true,
    hasRoute: false,
  ),
  outdoorCycle(
    primaryWork: CardioPrimaryWork.distanceAndPace,
    hasDistance: true,
    hasRoute: true,
    vehicleSpeedMetersPerSecond: 13.41,
  ),
  elliptical(
    primaryWork: CardioPrimaryWork.machineDistanceAndMets,
    hasDistance: true,
    hasRoute: false,
  ),
  stairClimbing(
    primaryWork: CardioPrimaryWork.flightsAndSteps,
    hasDistance: false,
    hasRoute: false,
  ),
  rowing(
    primaryWork: CardioPrimaryWork.machineDistanceAndMets,
    hasDistance: false,
    hasRoute: false,
  ),
  functionalStrength(
    primaryWork: CardioPrimaryWork.machineDistanceAndMets,
    hasDistance: false,
    hasRoute: false,
  );

  final CardioPrimaryWork primaryWork;
  final bool hasDistance;
  final bool hasRoute;

  /// Moving faster than this for half a minute is a car ride, not this
  /// activity: 7 mph on a walk, 15 mph on a run, 30 mph on a bike. Null indoors.
  final double? vehicleSpeedMetersPerSecond;

  bool get isRunOrWalk =>
      this == indoorWalk ||
      this == outdoorWalk ||
      this == indoorRun ||
      this == outdoorRun;

  String get displayName => nameAsCapitalizedWords;

  String get dbKey => name;

  static CardioType fromDbKey(String key) => values.firstWhere(
    (cardioType) => cardioType.name == key,
    orElse: () => outdoorRun,
  );
}

enum CardioPrimaryWork() {
  distanceAndPace,
  machineDistanceAndMets,
  flightsAndSteps,
}
